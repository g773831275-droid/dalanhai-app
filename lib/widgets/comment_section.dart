import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../pages/user_profile_page.dart';
import '../services/chat_link_util.dart';
import '../services/cloud_api.dart';
import '../services/cloud_models.dart';
import '../services/session_store.dart';
import '../theme/colors.dart';
import '../theme/typography.dart';
import '../utils/format_count.dart';
import 'hit_test_area.dart';
import 'user_avatar.dart';

/// 航海日志评论区（v2.9.7 评论系统 v2，交互对齐抖音）：
/// - 一级评论：头像/昵称 → 他人主页；长按 500ms → 复制/删除（权限）菜单；
///   💬 回复 / ❤️ 点赞；【作者】轻标识；日期展示
/// - 子评论：缩进树；▶@昵称 三角标识（回复子评论场景）；同款点赞/回复/长按
/// - 展开/收起：默认前 2 条 → 【查看全部 N 条回复】→ 转圈 loading → 收起
/// - @昵称正文蓝色高亮可点击（点击插入输入框）；atUserIds 仅预埋不触发通知
class CommentSection extends StatefulWidget {
  const CommentSection({
    super.key,
    required this.postId,
    required this.postAuthorUid,
    required this.myUid,
    required this.onReplyTap,
    required this.onCountChanged,
  });

  final int postId;
  final int postAuthorUid;

  /// 当前登录用户 uid（未登录为 null → 不显示删除项/不能点赞提示登录）
  final int? myUid;

  /// 点 💬：回调目标评论（详情页唤起回复输入框）
  final void Function(CloudComment target) onReplyTap;

  /// 帖子评论总数变化（删除评论后同步顶部计数）
  final void Function(int commentCount) onCountChanged;

  @override
  State<CommentSection> createState() => CommentSectionState();
}

/// 子评论线程（一条一级评论的回复集合 + 分页/展开状态）。
/// 预热阶段 list = 前 2 条（折叠展示）；展开后拉全部，收起仅视觉折叠回前 2 条。
class _ReplyThread {
  final List<CloudComment> list = <CloudComment>[];
  int total = 0;
  bool expanded = false;
  bool loading = false;

  bool get loadedAll => list.length >= total;

  /// 收起状态展示前 2 条
  List<CloudComment> visible() => expanded ? list : list.take(2).toList();
}

class CommentSectionState extends State<CommentSection> {
  final CloudApi _api = CloudApi.instance;
  final List<CloudComment> _comments = <CloudComment>[]; // 一级评论（时间正序）
  final Map<int, _ReplyThread> _threads = <int, _ReplyThread>{};
  final Map<int, GlobalKey> _itemKeys = <int, GlobalKey>{};

  bool _loading = true;
  bool _loadingMore = false;
  bool _reachedEnd = false;
  // 2026-12-22 分页风暴修复：页码按服务端回执推进（禁止用 _comments.length 推算——
  // 末页不满时 length 卡在页边界 → 页码恒算出同一页 → 死循环拉最后一页）。
  int _nextPage = 1; // 下一页页码；loadFirst 成功后 = 服务端回执 page+1
  int _consecutiveFailures = 0; // 连续失败计数（退避封顶）
  static const int _maxConsecutiveFailures = 3;
  // 2026-12-23 定位闭环：分页最近一次失败码（null=未失败/成功），供定位失败 toast 分类
  int? _lastLoadErrorCode;
  // 2026-12-23 定位闭环：定位会话号——新一轮 scrollToComment 使旧定位循环全部失效，
  // 防止连续点两条消息时旧加载/展开循环继续跑把新定位顶掉
  int _locateSession = 0;
  final Set<int> _likeBusy = <int>{}; // 评论点赞防抖
  bool _deleting = false;

  // @用户点击：recognizer 按 @名 缓存复用（跨 rebuild 保持同一实例，
  // 避免 rebuild 中途 dispose 打断进行中的手势）；State 销毁统一释放
  final Map<String, TapGestureRecognizer> _mentionTaps = <String, TapGestureRecognizer>{};

  /// v2.9.20 评论外链：recognizer 按链接缓存复用（与 _mentionTaps 同模式）
  final Map<String, TapGestureRecognizer> _linkTaps = <String, TapGestureRecognizer>{};
  String? _pressedMention; // 当前按压中的 @名（不含 @）→ 按压态半透明

  bool get _isLoggedIn => SessionStore.instance.hasToken;

  @override
  void initState() {
    super.initState();
    loadFirst();
  }

  GlobalKey _keyOf(int commentId) =>
      _itemKeys.putIfAbsent(commentId, () => GlobalKey());

  // ── 数据加载 ─────────────────────────────────────────────

  Future<void> loadFirst() async {
    try {
      final PagedComments r = await _api.fetchComments(widget.postId, page: 1, size: 10);
      if (!mounted) return;
      setState(() {
        _comments
          ..clear()
          ..addAll(r.list);
        _reachedEnd = !r.hasMore || r.list.isEmpty;
        _nextPage = r.page + 1; // 按服务端回执推进（r.page=1 → 下一页 2）
        _consecutiveFailures = 0; // 全量重拉 = 退避状态重置
        _loading = false;
      });
      _prefetchReplies(r.list); // 预热每条一级评论的前 2 条子回复（折叠展示）
    } on ApiException {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  /// 触底加载下一页（single-flight：_loadingMore 在途时并发调用直接被拒）。
  /// 返回本次结果：true = 成功推进 / 确认到底 / guard 拒绝（均不算失败）；
  /// false = 本次请求失败（403/429/5xx/网络异常/连续失败封顶），
  /// 自动定位循环（scrollToComment）收到 false 必须立即中止，禁止重发同一页。
  Future<bool> loadMore() async {
    if (_loadingMore || _reachedEnd || _loading) return true;
    // 退避封顶：连续失败达上限后不再自动发请求（loadFirst 全量重拉时重置）
    if (_consecutiveFailures >= _maxConsecutiveFailures) return false;
    _loadingMore = true;
    try {
      final PagedComments r =
          await _api.fetchComments(widget.postId, page: _nextPage, size: 10);
      if (!mounted) return true;
      setState(() {
        final known = _comments.map((c) => c.commentId).toSet();
        _comments.addAll(r.list.where((c) => !known.contains(c.commentId)));
        _reachedEnd = !r.hasMore || r.list.isEmpty; // 空页兜底到底
        _nextPage = r.page + 1; // 服务端回执页码 +1，与列表长度解耦
        _consecutiveFailures = 0;
        _lastLoadErrorCode = null;
      });
      _prefetchReplies(r.list);
      return true;
    } on ApiException catch (e) {
      _consecutiveFailures++;
      _lastLoadErrorCode = e.code; // 定位失败 toast 分类依据
      // 服务端明确拒绝/故障（风控 403、限频 429、5xx）→ 一次即封顶，
      // 不给自动循环任何重发同一页的机会（12-21 十连发 403 教训）
      if (e.code == 403 || e.code == 429 || (e.code >= 500 && e.code < 600)) {
        _consecutiveFailures = _maxConsecutiveFailures;
      }
      return false;
    } catch (_) {
      _consecutiveFailures++;
      _lastLoadErrorCode = -1; // 网络/解析异常
      return false;
    } finally {
      _loadingMore = false;
      if (mounted) setState(() {});
    }
  }

  /// 预热子回复：默认折叠展示前 2 条（超过 2 条出「查看余下 X 条回复」按钮）。
  /// 只拉有回复且未加载过 thread 的一级评论。
  /// 并发限流（同时≤3）避免详情页打开瞬间的请求风暴；单条 8s 硬超时；
  /// 失败/超时移除 thread 交由渲染层兜底按钮接管（可重试），不留空壳。
  Future<void> _prefetchReplies(List<CloudComment> parents) async {
    final List<CloudComment> queue = parents
        .where((c) => c.replyCount > 0 && !_threads.containsKey(c.commentId))
        .toList();
    if (queue.isEmpty) return;
    const int maxInFlight = 3;
    int cursor = 0;

    Future<void> worker() async {
      while (mounted && cursor < queue.length) {
        final CloudComment c = queue[cursor++];
        final _ReplyThread t = _threadOf(c.commentId); // 先建：渲染层出加载圈
        t
          ..loading = true
          ..total = c.replyCount;
        if (mounted) setState(() {});
        try {
          final PagedComments r = await _api
              .fetchReplies(c.commentId, page: 1, size: 2)
              .timeout(const Duration(seconds: 8));
          if (!mounted) return;
          setState(() {
            final Set<int> known = t.list.map((x) => x.commentId).toSet();
            t.list.addAll(r.list.where((x) => !known.contains(x.commentId)));
            t.total = r.total; // 后端口径的子回复总数（与「X 条回复」标注对齐）
            t.loading = false;
          });
        } on ApiException {
          if (mounted) setState(() => _threads.remove(c.commentId));
        } on TimeoutException {
          if (mounted) setState(() => _threads.remove(c.commentId));
        }
      }
    }

    await Future.wait(<Future<void>>[
      for (int i = 0; i < maxInFlight; i++) worker(),
    ]);
  }

  /// 发送成功后插入一级评论（追加尾部，时间正序口径）
  void insertComment(CloudComment c) {
    setState(() => _comments.add(c));
    _scrollTo(c.commentId);
  }

  /// 发送成功后插入子评论（对齐抖音实时行为）：
  /// 收起状态：≤2 直接展示，>2 维持前 2、按钮 N+1；展开状态：直接追加
  void insertReply(CloudComment reply) {
    final rootId = reply.rootCommentId;
    if (rootId == null) return;
    final t = _threads.putIfAbsent(rootId, () {
      final parent = _comments.where((c) => c.commentId == rootId).firstOrNull;
      return _ReplyThread()..total = parent?.replyCount ?? 0;
    });
    setState(() {
      if (!t.list.any((x) => x.commentId == reply.commentId)) t.list.add(reply);
      t.total += 1;
      final parentIdx = _comments.indexWhere((c) => c.commentId == rootId);
      if (parentIdx >= 0) {
        _comments[parentIdx] = _comments[parentIdx].copyWith(replyCount: t.total);
      }
    });
    _scrollTo(reply.commentId);
  }

  /// 滚动定位到刚发布的评论/子评论
  void _scrollTo(int commentId) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _keyOf(commentId).currentContext;
      if (ctx != null) Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 300));
    });
  }

  // ── v2.9.9 消息中心：定位到指定评论（子评论先展开其根线程）──
  int? _highlightCommentId; // 定位高亮（金色边框，2s 后消退）

  GlobalKey? _locateContext(int commentId) {
    if (_keyOf(commentId).currentContext != null) return _keyOf(commentId);
    // 子评论：找到所属根评论线程 → 展开 → 定位根块（子评论在根块内可见）
    for (final e in _threads.entries) {
      if (e.value.list.any((x) => x.commentId == commentId)) {
        if (!e.value.expanded) unawaited(_expandReplies(e.key));
        return _keyOf(e.key);
      }
    }
    return null;
  }

  /// 外部（消息中心）定位：目标可能不在首页 → 逐页 loadMore 直到找到或到底。
  /// 2026-12-23 定位闭环重构（uid23 末页竞态实锤：44 条顶层评论目标在第 5 页，
  /// loadMore setState 后同微任务查 key → 行未 build → currentContext=null →
  /// 被误判为子回复 → 逐根展开 30+ 请求撞 403 → 静默放弃）：
  /// ① 加载完成后等一帧（endOfFrame）再查 key；
  /// ② 数据层确认目标已在 _comments → 直接滚动，不再逐根展开；
  /// ③ 仅当已到底且数据层确认不在 _comments（探针已确认存在 → 必为子回复）才进展开；
  ///    加载不完整（失败/未到底）不展开——数据不能证明它不是顶层；
  /// ④ 失败不静默：403/429 →「操作频繁」；其余 →「暂时无法定位」
  ///    （「已删除」仍由消息中心探针 404 →「该评论已删除」负责）；
  /// ⑤ 会话号防顶掉：新一轮定位使旧循环全部失效；403 终止本轮，不重复请求硬闯。
  Future<void> scrollToComment(int commentId) async {
    final int session = ++_locateSession;
    // 等首屏评论加载完成（loadFirst 期间 loadMore 会被 _loading guard 拒绝）
    for (int i = 0; i < 50 && _loading; i++) {
      await Future.delayed(const Duration(milliseconds: 100));
      if (session != _locateSession || !mounted) return;
    }
    bool loadFailed = false;
    int? errCode;
    for (int i = 0; i < 10 && !_reachedEnd; i++) {
      if (_locateContext(commentId) != null) break;
      // 2026-12-22 分页风暴修复：loadMore 失败（403/429/5xx/网络/退避封顶）
      // → 立即中止定位循环，禁止重发同一页（此前 403 静默吞掉后循环继续
      // → 同一页十连发 403）。目标不存在时由 _reachedEnd 到底自然终止，
      // 循环次数上界 10 兜底，定位有界。
      final bool advanced = await loadMore();
      if (!advanced) {
        loadFailed = true;
        errCode = _lastLoadErrorCode;
        break;
      }
      if (session != _locateSession || !mounted) return;
    }
    var key = _locateContext(commentId);
    // ① 等渲染：刚 load 的行完成 build 后 GlobalKey.currentContext 才有值。
    //    延迟轮询实现（生产 50ms≈3 帧足够；兼容测试 FakeAsync——endOfFrame
    //    在无 pump 的测试绑定里永不完成，曾致 flutter test 整体挂死 15 分钟）
    for (int i = 0; i < 6 && key == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      if (session != _locateSession || !mounted) return;
      key = _locateContext(commentId);
    }
    // ② 数据层确认目标已是顶层评论 → 直接滚动（绝不进展开流程）；
    //    行 build 异常迟缓时再给一轮渲染耐心（总等待上限 ~800ms）
    if (key == null && _comments.any((c) => c.commentId == commentId)) {
      for (int i = 0; i < 10 && key == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        if (session != _locateSession || !mounted) return;
        key = _locateContext(commentId);
      }
    }
    // ③ 数据层确认不是顶层（已到底 + 不在 _comments）才允许进展开流程；
    //    展开中任一失败（403/超时/网络）→ 终止本轮，不靠重复请求硬闯
    if (key == null && !loadFailed && _reachedEnd
        && !_comments.any((c) => c.commentId == commentId)) {
      final (int? rootId, int? err) =
          await _searchRepliesAcrossThreads(commentId, session);
      if (session != _locateSession || !mounted) return;
      if (rootId != null) {
        key = _locateContext(commentId);
      } else {
        errCode = err;
      }
    }
    if (session != _locateSession || !mounted) return;
    if (key == null) {
      // ④ 失败不静默，按失败类型区分文案
      if (errCode == 403 || errCode == 429) {
        _toast('操作频繁，请稍后再试');
      } else {
        _toast('暂时无法定位到该评论');
      }
      return;
    }
    setState(() => _highlightCommentId = commentId);
    void anchor() {
      final ctx = key!.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 400), alignment: 0.1);
      }
    }

    WidgetsBinding.instance.addPostFrameCallback((_) => anchor());
    // 2026-12-24 末页目标回归修复：帖子正文/截图解码晚于评论渲染时，
    // 上方内容增高会把已锚定的视口重新顶开（post 195 末条实测：锚定后
    // 视口被顶回列表顶部）。300/700/1200ms 三次重新锚定直到布局稳定；
    // 高亮同步延至 3s 并加会话守卫（旧会话不得清掉新会话的高亮）
    for (final int delayMs in const [300, 700, 1200]) {
      Future.delayed(Duration(milliseconds: delayMs), () {
        if (session != _locateSession || !mounted) return;
        anchor();
      });
    }
    Future.delayed(const Duration(milliseconds: 3000), () {
      if (mounted && _locateSession == session) {
        setState(() => _highlightCommentId = null);
      }
    });
  }

  /// 逐根评论展开拉全回复链查找目标子回复（v2.0.7 评论回复消息定位兜底）。
  /// 返回 (命中根评论 id, 失败码)：rootId=null 表示查完未命中；
  /// errCode != null 表示本轮因展开失败（403/429/超时/网络）提前终止——
  /// 2026-12-23 闭环：失败必须终止整轮，禁止换根继续硬闯（请求风暴撞风控）。
  /// 每根循环调用 _expandReplies 按 20 条/页拉到 loadedAll；防死循环保护：
  /// 页间已加载数无增长（total 口径异常/空页）即跳下一根。
  /// [session] 定位会话号：新一轮 scrollToComment 进入后旧循环立即失效。
  Future<(int?, int?)> _searchRepliesAcrossThreads(int commentId, int session) async {
    for (final CloudComment parent in List.of(_comments)) {
      if (parent.replyCount <= 0) continue; // 无回复的根评论直接跳过
      if (!mounted || session != _locateSession) return (null, null);
      final _ReplyThread t = _threadOf(parent.commentId);
      if (t.list.any((x) => x.commentId == commentId)) return (parent.commentId, null);
      // 展开拉全：直到 loadedAll 或页间无新增（防御 total 口径异常死循环）
      int prev = -1;
      while (t.list.length < t.total && t.list.length != prev) {
        prev = t.list.length;
        final int? err = await _expandReplies(parent.commentId);
        if (err != null) return (null, err); // 本轮失败即终止，不硬闯
        if (t.list.any((x) => x.commentId == commentId)) return (parent.commentId, null);
        if (!mounted || session != _locateSession) return (null, null);
      }
      if (t.list.any((x) => x.commentId == commentId)) return (parent.commentId, null);
    }
    return (null, null);
  }

  // ── 子评论展开/收起 ──────────────────────────────────────

  _ReplyThread _threadOf(int rootId) {
    return _threads.putIfAbsent(rootId, () {
      final parent = _comments.where((c) => c.commentId == rootId).firstOrNull;
      return _ReplyThread()..total = parent?.replyCount ?? 0;
    });
  }

  /// 展开：从当前已加载数继续向后拉（首页预热了前 2 条 size=2；
  /// 展开与已加载的去重合并；total 超过单页上限时按钮继续分页）。
  /// ⚠️ 后端 pageParams 把 size 钳制到 ≤20：此前请求 size=50 实际只回 20 条，
  /// 而页码分母用的是请求值 50 → page 恒为 1 → 「查看余下 N 条回复」点击
  /// 永远重拉第 1 页、去重后列表不变（回复最多只能看到 20 条的故障根因）。
  /// 页码必须按后端实际生效的每页 20 条推算。
  static const int _replyPageSize = 20; // 与后端 pageParams 钳制上限对齐

  /// 返回 null = 成功（或 loading 在途无可拉取）；否则为失败码
  /// （ApiException.code / -1=网络解析异常），供定位闭环区分 toast 文案
  /// 并在 403/429 时终止整轮展开搜索（2026-12-23）。
  Future<int?> _expandReplies(int rootId) async {
    final t = _threadOf(rootId);
    if (t.loading) return null;
    t.loading = true;
    if (mounted) setState(() {}); // 按钮位置换转圈
    try {
      // 预热的 2 条被第 1 页覆盖去重，不影响偏移：2→page1、20→page2、40→page3…
      final int page = t.expanded ? (t.list.length / _replyPageSize).floor() + 1 : 1;
      final PagedComments r =
          await _api.fetchReplies(rootId, page: page, size: _replyPageSize);
      if (!mounted) return null;
      setState(() {
        final known = t.list.map((x) => x.commentId).toSet();
        t.list.addAll(r.list.where((x) => !known.contains(x.commentId)));
        t.total = r.total;
        t.expanded = true;
      });
      return null;
    } on ApiException catch (e) {
      // 失败静默：按钮复原可重试（需求 15）；失败码上抛给定位闭环分类
      return e.code;
    } catch (_) {
      return -1; // 网络/解析异常
    } finally {
      t.loading = false;
      if (mounted) setState(() {});
    }
  }

  void _collapseReplies(int rootId) {
    setState(() => _threadOf(rootId).expanded = false);
  }

  // ── 点赞（防抖）─────────────────────────────────────────

  Future<void> _toggleCommentLike(CloudComment c) async {
    if (_likeBusy.contains(c.commentId)) return;
    if (!_isLoggedIn) {
      _toast('请先登录后再点亮航标');
      return;
    }
    _likeBusy.add(c.commentId);
    try {
      final LikeResult r = await _api.toggleCommentLike(c.commentId);
      if (!mounted) return;
      setState(() => _replace(c.copyWith(likeCount: r.likeCount, liked: r.liked)));
    } on ApiException catch (e) {
      _toast(e.code == 401 ? '登录已失效，请重新登录' : e.message);
    } finally {
      _likeBusy.remove(c.commentId);
    }
  }

  /// 按评论 id 在一级/子评论两层替换（乐观更新用）
  void _replace(CloudComment updated) {
    final i = _comments.indexWhere((x) => x.commentId == updated.commentId);
    if (i >= 0) {
      _comments[i] = updated;
      return;
    }
    final rootId = updated.rootCommentId;
    if (rootId == null) return;
    final t = _threads[rootId];
    if (t == null) return;
    final j = t.list.indexWhere((x) => x.commentId == updated.commentId);
    if (j >= 0) t.list[j] = updated;
  }

  // ── 删除（长按菜单入口，二次确认在详情页/本组件弹窗）────────

  Future<void> _confirmDelete(CloudComment c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.deep,
        title: Text('删除评论', style: const TextStyle(color: AppColors.textPrimary, fontSize: 16)),
        content: Text(
          c.isReply ? '删除该回复？其下属回复将一并移除' : '删除该评论？其下属全部回复将一并移除',
          style: const TextStyle(color: AppColors.textPrimary, fontSize: 13),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('取消')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('删除', style: TextStyle(color: AppColors.coral)),
          ),
        ],
      ),
    );
    if (ok != true || _deleting || !mounted) return;
    _deleting = true;
    try {
      final int remain = await _api.deleteComment(c.commentId);
      if (!mounted) return;
      setState(() {
        widget.onCountChanged(remain);
        if (c.isReply) {
          final t = _threads[c.rootCommentId];
          if (t != null) {
            t.list.removeWhere((x) => x.commentId == c.commentId);
            t.total = (t.total - 1).clamp(0, 1 << 31);
            // 剩余 ≤2 自动收起、去按钮（需求 13）
            if (t.total <= 2) t.expanded = false;
            final parentIdx = _comments.indexWhere((x) => x.commentId == c.rootCommentId);
            if (parentIdx >= 0) {
              _comments[parentIdx] = _comments[parentIdx].copyWith(replyCount: t.total);
            }
          }
        } else {
          _comments.removeWhere((x) => x.commentId == c.commentId);
          _threads.remove(c.commentId);
        }
      });
      _toast('已删除');
    } on ApiException catch (e) {
      _toast(e.code == 401 ? '登录已失效，请重新登录' : e.message);
    } finally {
      _deleting = false;
    }
  }

  // ── 长按菜单（复制 / 删除 / 取消）────────────────────────

  Future<void> _showActions(CloudComment c, {int? parentAuthorUid}) async {
    final me = widget.myUid;
    final canDelete = me != null &&
        (c.author.uid == me || widget.postAuthorUid == me || (parentAuthorUid != null && parentAuthorUid == me));
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        margin: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.deep,
          border: Border.all(color: AppColors.gold.withValues(alpha: 0.35)),
          borderRadius: BorderRadius.circular(18),
          boxShadow: AppColors.cardShadow,
        ),
        child: SafeArea(
          top: false,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _sheetItem('复制', () => Navigator.pop(context, 'copy')),
            if (canDelete)
              _sheetItem('删除评论', () => Navigator.pop(context, 'delete'),
                  color: AppColors.coral),
            _sheetItem('取消', () => Navigator.pop(context)),
          ]),
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'copy') {
      await Clipboard.setData(ClipboardData(text: c.content));
      if (!mounted) return;
      _toast('已复制');
    } else if (action == 'delete') {
      await _confirmDelete(c);
    }
  }

  Widget _sheetItem(String label, VoidCallback onTap, {Color? color}) {
    return InkWell(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 15),
        alignment: Alignment.center,
        child: Text(label,
            style: TextStyle(
                color: color ?? AppColors.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w600)),
      ),
    );
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
          content: Text(msg, style: const TextStyle(color: AppColors.textPrimary, fontSize: 13)),
          backgroundColor: AppColors.cardSolid,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(milliseconds: 800)),
    );
  }

  // ── UI ─────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: Center(child: CircularProgressIndicator(color: AppColors.gold, strokeWidth: 2)),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_comments.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: Text('暂无评论，快来抢沙发',
                  style: TextStyle(color: AppColors.textTertiary, fontSize: 12)),
            ),
          )
        else
          ..._comments.map((c) => _buildComment(c)),
        if (_loadingMore)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Center(
                child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))),
          ),
      ],
    );
  }

  /// 评论正文：用户手敲的 @昵称 蓝色高亮【可点击 → 跳转该用户主页】；
  /// 点击时经 @用户搜索接口按昵称精确解析 uid（后端评论 atUserIds 无昵称映射，
  /// 位置对齐不可靠）；按压中半透明反馈。非 @ 文本保持原样不可点击。
  /// v2.9.20 外链识别（与正文 MentionText 同口径）：URL 段优先切出，
  /// URL 之间的普通文本内再切 @段；链接轻点 → 白名单直开/非白名单风险提示弹窗。
  /// 复制逻辑不变：评论区仍为整条复制（无选区，不影响划词）。
  List<InlineSpan> _buildContentSpans(String content) {
    final spans = <InlineSpan>[];
    final regex = RegExp(r'@[^@\s，。！？；、]+');
    var cursor = 0;
    for (final RegExpMatch m in kUrlPattern.allMatches(content)) {
      final link = trimTrailingPunctuation(m.group(0)!);
      final linkEnd = m.start + link.length;
      if (m.start > cursor) {
        _buildMentionSpans(spans, content.substring(cursor, m.start), regex);
      }
      spans.add(TextSpan(
        text: link,
        style: const TextStyle(
          color: Color(0xFF1668DC), // 与正文/群聊同款链接蓝
          fontSize: 13,
          height: 1.4,
          decoration: TextDecoration.underline,
        ),
        recognizer: _linkRecognizerOf(link),
      ));
      cursor = linkEnd;
    }
    if (cursor < content.length) {
      _buildMentionSpans(spans, content.substring(cursor), regex);
    }
    return spans;
  }

  void _buildMentionSpans(List<InlineSpan> spans, String seg, RegExp regex) {
    var last = 0;
    for (final m in regex.allMatches(seg)) {
      if (m.start > last) spans.add(_plainSpan(seg.substring(last, m.start)));
      final text = m.group(0)!; // 含 @ 前缀
      final name = text.substring(1);
      final pressed = _pressedMention == name;
      spans.add(TextSpan(
        text: text,
        style: TextStyle(
          color: pressed ? AppColors.sky.withValues(alpha: 0.6) : AppColors.sky,
          fontSize: 13,
          height: 1.4,
        ),
        recognizer: _mentionRecognizerOf(name),
      ));
      last = m.end;
    }
    if (last < seg.length) spans.add(_plainSpan(seg.substring(last)));
  }

  TapGestureRecognizer _linkRecognizerOf(String url) {
    return _linkTaps.putIfAbsent(url, () {
      final r = TapGestureRecognizer();
      r.onTap = () => openExternalLink(context, url);
      return r;
    });
  }

  InlineSpan _plainSpan(String s) => TextSpan(
      text: s, style: const TextStyle(color: AppColors.textPrimary, fontSize: 13, height: 1.4));

  TapGestureRecognizer _mentionRecognizerOf(String name) {
    return _mentionTaps.putIfAbsent(name, () {
      final r = TapGestureRecognizer();
      r.onTapDown = (_) {
        if (mounted) setState(() => _pressedMention = name);
      };
      r.onTapUp = (_) {
        if (mounted && _pressedMention == name) setState(() => _pressedMention = null);
      };
      r.onTapCancel = () {
        if (mounted && _pressedMention == name) setState(() => _pressedMention = null);
      };
      r.onTap = () {
        if (mounted && _pressedMention == name) setState(() => _pressedMention = null);
        _openMentionProfile(name);
      };
      return r;
    });
  }

  /// @昵称 → 搜索接口精确匹配昵称 → 用户主页（游客可读，无需登录）；
  /// 找不到/接口异常给提示；
  /// v2.9.11 账号注销：命中已注销用户 → 静默不跳转不弹窗（AGENTS.md §12.1.4）
  Future<void> _openMentionProfile(String name) async {
    try {
      final list = await _api.searchUsers(name, includeClosed: true);
      CloudUserSearchItem? match;
      for (final u in list) {
        if (u.nickname == name) {
          match = u;
          break;
        }
      }
      if (!mounted) return;
      if (match == null) {
        _toast('未找到该船员');
        return;
      }
      if (match.closed) return; // 已注销用户：无响应（不跳转/不报错/不弹窗）
      _openProfile(match.userId);
    } on ApiException catch (e) {
      _toast(e.code == 401 ? '登录已失效，请重新登录' : '未找到该船员');
    }
  }

  @override
  void dispose() {
    for (final r in _mentionTaps.values) {
      r.dispose();
    }
    _mentionTaps.clear();
    for (final r in _linkTaps.values) {
      r.dispose();
    }
    _linkTaps.clear();
    super.dispose();
  }

  /// 统一日期展示（需求：与帖子格式一致 yyyy-MM-dd HH:mm:ss；
  /// 后端 SQLite datetime('now','localtime') 已是完整格式，直接透传；
  /// 防御性归一：兼容 ISO 'T' 分隔与毫秒尾缀）
  static String _fmtDate(String raw) {
    final s = raw.trim().replaceAll('T', ' ');
    final end = s.indexOf('.');
    final base = end > 0 ? s.substring(0, end) : s;
    return base.length >= 19 ? base.substring(0, 19) : base;
  }

  void _openProfile(int uid, {bool closed = false}) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => UserProfilePage(uid: uid)),
    );
  }

  /// 昵称行：昵称 +【作者】轻标识 + [回复关系标签] + 日期。
  /// 抖音式布局：昵称/回复标签区整体 Expanded 占满除时间外的宽度（短昵称时
  /// 内容仍靠左），时间固定贴右边缘（right:4 安全边距）——所有评论共用同一条
  /// 右基准线，短/长昵称均不漂移。
  /// [replyToNickname]/[replyToUid] 非 null（场景B）→ 昵称右侧追加纤细回复
  /// 指向箭头 + 被回复昵称；头部两个昵称点击均【跳转用户主页】（不填充@）。
  Widget _nameRow(CloudComment c,
      {double fontSize = 12, String? replyToNickname, int? replyToUid}) {
    return Row(children: [
      Expanded(
        child: Row(children: [
          Flexible(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _openProfile(c.author.uid, closed: c.author.closed),
              onLongPress: null,
              child: Text(c.author.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.textPrimary, fontSize: fontSize)),
            ),
          ),
          if (c.isPostAuthor) ...[
            const SizedBox(width: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                border: Border.all(color: AppColors.gold.withValues(alpha: 0.5)),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text('作者',
                  style: const TextStyle(color: AppColors.gold, fontSize: 9)),
            ),
          ],
          if (replyToNickname != null) ...[
            const SizedBox(width: 4),
            // 纤细回复指向箭头（Icons.reply 水平翻转 → 指向右侧被回复人）
            Transform.flip(
              flipX: true,
              child: Icon(Icons.reply, size: fontSize + 1, color: AppColors.sub),
            ),
            const SizedBox(width: 2),
            Flexible(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: replyToUid == null
                    // v2.9.11 账号注销：被回复者已匿名（后端昵称快照改写）时点击无响应
                    ? null
                    : () => _openProfile(replyToUid,
                        closed: replyToNickname == '已注销用户'),
                child: Text(replyToNickname,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppColors.textSecondary, fontSize: fontSize - 0.5)),
              ),
            ),
          ],
        ]),
      ),
      Padding(
        padding: const EdgeInsets.only(right: 4),
        child: Text(_fmtDate(c.createdAt),
            maxLines: 1,
            style: AppTypography.caption.copyWith(fontSize: 10)),
      ),
    ]);
  }

  /// 💬回复 / ❤️点赞 操作行（抖音式布局）：
  /// 💬回复居左（缩进对齐内容），❤️点赞+数字居右，与头部时间共用右基准线
  /// （右侧留 4px 安全边距，不贴屏幕边缘）
  Widget _actionRow(CloudComment c) {
    return Row(children: [
      const SizedBox(width: 24),
      HitTestArea(
        insets: const EdgeInsets.symmetric(horizontal: 3, vertical: 11),
        onTap: () => widget.onReplyTap(c),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          child: Row(children: [
            const Text('💬', style: TextStyle(fontSize: 13)),
            const SizedBox(width: 3),
            Text('${c.isReply ? 0 : c.replyCount}',
                style: const TextStyle(color: AppColors.textTertiary, fontSize: 11)),
          ]),
        ),
      ),
      const Spacer(),
      HitTestArea(
        insets: const EdgeInsets.symmetric(horizontal: 3, vertical: 11),
        onTap: () => _toggleCommentLike(c),
        child: Padding(
          padding: const EdgeInsets.only(left: 8, right: 4, top: 2, bottom: 2),
          child: Row(children: [
            Text(c.liked ? '❤️' : '🤍', style: const TextStyle(fontSize: 13)),
            const SizedBox(width: 3),
            Text(formatCompactCount(c.likeCount),
                style: TextStyle(
                    color: c.liked ? AppColors.coral : AppColors.textTertiary, fontSize: 11)),
          ]),
        ),
      ),
    ]);
  }

  /// 一级评论（含子评论预览/展开）
  Widget _buildComment(CloudComment c) {
    final t = _threads[c.commentId];
    final highlighted = _highlightCommentId != null &&
        (c.commentId == _highlightCommentId ||
            (_threads[c.commentId]?.list.any((x) => x.commentId == _highlightCommentId) ?? false));
    return Container(
      key: _keyOf(c.commentId),
      margin: const EdgeInsets.only(bottom: 14),
      decoration: highlighted
          ? BoxDecoration(
              border: Border.all(color: AppColors.gold, width: 1),
              borderRadius: BorderRadius.circular(10),
            )
          : null,
      padding: highlighted ? const EdgeInsets.all(6) : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onLongPress: () => _showActions(c),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _openProfile(c.author.uid, closed: c.author.closed),
              child: Container(
                width: 28,
                height: 28,
                decoration:
                    const BoxDecoration(shape: BoxShape.circle, color: AppColors.ocean),
                alignment: Alignment.center,
                child: UserAvatar(
                  avatar: c.author.avatar,
                  fallbackText: c.author.displayName,
                  size: 28,
                  fontSize: 12,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _nameRow(c),
                const SizedBox(height: 2),
                Text.rich(TextSpan(children: _buildContentSpans(c.content))),
                const SizedBox(height: 4),
                _actionRow(c),
              ],
            )),
          ]),
        ),
        // 子评论（缩进树）。三态兜底：预热成功有数据 / thread 缺失且 replyCount>2 /
        // thread 空壳（挂起或失败）——空壳时出加载圈或「查看 N 条回复」按钮，禁止纯空白
        if ((t != null && t.list.isNotEmpty) ||
            (t == null && c.replyCount > 2) ||
            (t != null && t.total > 0 && t.list.isEmpty)) ...[
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(left: 36),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ...?t?.visible().map((r) => _buildReply(r, parent: c)),
                // 按钮显示：预热失败兜底(t==null) / 收起态超2条 / 展开分页中 / 展开完（收起回复）
                if (t == null || t.loading || t.total > 2 || (t.expanded && !t.loadedAll))
                  _buildExpandButton(c.commentId, t ?? _threadOf(c.commentId)),
              ],
            ),
          ),
        ],
      ]),
    );
  }

  /// 子评论条目（缩进 + 场景B ▶@昵称）
  Widget _buildReply(CloudComment r, {required CloudComment parent}) {
    return Container(
      key: _keyOf(r.commentId),
      margin: const EdgeInsets.only(bottom: 10),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onLongPress: () => _showActions(r, parentAuthorUid: parent.author.uid),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _openProfile(r.author.uid, closed: r.author.closed),
            child: Container(
              width: 22,
              height: 22,
              decoration:
                  const BoxDecoration(shape: BoxShape.circle, color: AppColors.ocean),
              alignment: Alignment.center,
              child: UserAvatar(
                avatar: r.author.avatar,
                fallbackText: r.author.displayName,
                size: 22,
                fontSize: 10,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 回复关系标签在头部：回复昵称 [纤细箭头 被回复昵称]（场景B），
              // 两个昵称点击均跳主页；正文剥离系统预填的 @前缀，只渲染用户原文
              _nameRow(r,
                  fontSize: 11,
                  replyToNickname: r.replyToNickname,
                  replyToUid: r.replyToUid),
              const SizedBox(height: 2),
              Text.rich(TextSpan(
                  children: _buildContentSpans(_stripReplyPrefix(r)))),
              const SizedBox(height: 4),
              _actionRow(r),
            ],
          )),
        ]),
      ),
    );
  }

  /// 剥离历史数据正文开头的系统预填 @被回复人 前缀（渲染层处理，数据不动）；
  /// 用户自己手敲的 @ 不受影响
  String _stripReplyPrefix(CloudComment r) {
    final n = r.replyToNickname;
    if (n == null || n.isEmpty) return r.content;
    return r.content.replaceFirst(
        RegExp('^@${RegExp.escape(n)}\\s*'), '');
  }

  /// 展开/收起按钮（查看余下 X 条回复 / 转圈 / 收起回复）。
  /// 渲染前提由调用方保证：total > 2 或展开未加载完时才出现。
  Widget _buildExpandButton(int rootId, _ReplyThread t) {
    Widget child;
    if (t.loading) {
      child = const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.sky)),
      );
    } else if (t.expanded && t.loadedAll) {
      child = const Text('收起回复',
          style: TextStyle(color: AppColors.sky, fontSize: 12));
    } else {
      // 收起状态：X = 总数 - 已展示前2条；展开分页中：X = 总数 - 已加载
      final n = t.expanded ? (t.total - t.list.length) : (t.total - 2);
      child = Text('查看余下 $n 条回复',
          style: const TextStyle(color: AppColors.sky, fontSize: 12));
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (t.loading) return;
        if (t.expanded && t.loadedAll) {
          _collapseReplies(rootId);
        } else {
          unawaited(_expandReplies(rootId));
        }
      },
      child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: child),
    );
  }
}
