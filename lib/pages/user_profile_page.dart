import 'dart:async';

import 'package:flutter/material.dart';

import '../services/cloud_api.dart';
import '../services/cloud_feed.dart';
import '../services/cloud_models.dart';
import '../services/session_store.dart';
import '../services/social_state.dart';
import '../pages/dm_chat_page.dart';
import '../theme/colors.dart';
import '../theme/typography.dart';
import '../widgets/cloud_post_card.dart';
import '../widgets/follow_list_sheet.dart';
import '../widgets/profile_sections.dart';
import '../widgets/sail_level_tag.dart';
import '../widgets/social_dialogs.dart';
import '../widgets/user_avatar.dart';

/// 他人主页 / 自身公开访客预览（v2.9.6，同一页面双视角）。
///
/// 视角规则（需求二/四）：
/// - 点击帖子/评论内他人头像 → 进入对应他人主页
/// - 港口页/自己的日志详情页点击自己头像 → 以访客视角预览自己的公开主页
///   （完全等同于他人查看效果：无编辑、无设置、无船员服务菜单）
/// - 仅底部船长 Tab 入口才是本人管理视角（captain_tab.dart）
///
/// 结构：头像区（头像+昵称+航级标签占位+简介）→ 操作按钮行（关注/发消息/···，
/// 自身预览不显示）→ 数据统计栏（关注/粉丝数字可点弹列表）→ 征服证书专区
/// （横向滚动卡片）→ 航海日志流式列表（无 Tab 栏，卡片样式与港口流一致）。
class UserProfilePage extends StatefulWidget {
  const UserProfilePage({super.key, required this.uid});

  /// 目标用户云端 id（传自己的 uid 即为访客视角公开预览）
  final int uid;

  @override
  State<UserProfilePage> createState() => _UserProfilePageState();
}

class _UserProfilePageState extends State<UserProfilePage> {
  final CloudApi _api = CloudApi.instance;
  final ScrollController _scrollCtrl = ScrollController();

  CloudUserProfile? _profile;
  final List<CloudPost> _posts = <CloudPost>[];
  int _postsTotal = 0;
  bool _loadingProfile = true;
  bool _loadingPosts = true;
  bool _loadingMore = false;
  bool _reachedEnd = false;
  bool _followBusy = false;
  String? _fatal; // 404（用户不存在/双向拉黑）等整页占位
  CloudSupporterBadge _badge = CloudSupporterBadge.none; // 他人徽章（has 才展示）

  // 卡片点赞：防连点按帖隔离（复用 cloud_api.toggleLike 幂等接口）
  final Set<int> _likeBusy = <int>{};
  StreamSubscription<LikeChangedEvent>? _likeSub;

  @override
  void initState() {
    super.initState();
    _loadProfile();
    _loadPostsFirst();
    _scrollCtrl.addListener(_onScroll);
    // 详情页点赞/取消赞 → 本列表按 postId 精确同步（幂等，不重复调接口）
    _likeSub = kLikeChangedSignal.stream.listen(_onLikeChanged);
  }

  @override
  void dispose() {
    _likeSub?.cancel();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollCtrl.position.pixels >
        _scrollCtrl.position.maxScrollExtent - 300) {
      _loadMorePosts();
    }
  }

  /// 拉取主页资料。[silent]=true 时失败不改整页为错误态（对账场景用：
  /// 乐观值已展示，失败静默，下拉刷新会再次拉取对账）
  Future<void> _loadProfile({bool silent = false}) async {
    try {
      // 主页资料 + 他人徽章并行拉取（徽章失败静默 none，不影响主页）
      final results = await Future.wait([
        _api.fetchUserProfile(widget.uid),
        _api.fetchUserBadge(widget.uid),
      ]);
      final p = results[0] as CloudUserProfile;
      final badge = results[1] as CloudSupporterBadge;
      if (!mounted) return;
      // 关注状态写入全局缓存（详情页/主页双向同步）
      FollowState.instance.set(p.uid, p.following);
      setState(() {
        _profile = p;
        _badge = badge;
        _loadingProfile = false;
      });
    } on ApiException catch (e) {
      if (!mounted || silent) return;
      setState(() {
        _fatal = e.code == 404 ? '该船长已消失在茫茫大海' : e.message;
        _loadingProfile = false;
      });
    }
  }

  Future<void> _loadPostsFirst() async {
    try {
      final r = await _api.fetchUserPosts(widget.uid);
      if (!mounted) return;
      setState(() {
        _postsTotal = r.total;
        _posts.addAll(r.list);
        _reachedEnd = !r.hasMore;
        _loadingPosts = false;
      });
    } on ApiException {
      if (!mounted) return;
      setState(() => _loadingPosts = false); // 日志失败不阻塞整页
    }
  }

  Future<void> _loadMorePosts() async {
    if (_loadingMore || _reachedEnd || _loadingPosts) return;
    _loadingMore = true;
    final page = (_posts.length / 10).floor() + 1;
    try {
      final r = await _api.fetchUserPosts(widget.uid, page: page);
      if (!mounted) return;
      final known = _posts.map((p) => p.postId).toSet();
      setState(() {
        _postsTotal = r.total;
        _posts.addAll(r.list.where((p) => !known.contains(p.postId)));
        _reachedEnd = !r.hasMore;
      });
    } on ApiException {
      // 追加失败静默（下次触底再试）
    } finally {
      _loadingMore = false;
    }
  }

  // ── 卡片红心点赞（2026-12-21 开通，与港口流/详情页同口径）──
  //
  // 乐观切换 → POST /api/post/:id/like（幂等 toggle）→ 服务器值对账；
  // 失败回滚乐观值；_likeBusy 按帖隔离，同帖在途忽略重复点击。
  // ⚠️ 在途期间列表可能被下拉刷新整体重拉（_onRefresh clear+addAll 下标全失效）：
  // 回包/回滚一律按 postId 重新 indexWhere 定位——查不到静默丢弃，
  // 绝不使用发起时的旧下标回写（防越界/错位写错对象）。
  Future<void> _toggleLike(int postId) async {
    if (_likeBusy.contains(postId)) return;
    if (!SessionStore.instance.hasToken) {
      _toast('请先登录后再点亮航标');
      return;
    }
    final i = _posts.indexWhere((p) => p.postId == postId);
    if (i < 0) return;
    final before = _posts[i];
    _likeBusy.add(postId);
    setState(() {
      _posts[i] = before.copyWith(
        likeCount: (before.likeCount + (before.liked ? -1 : 1)).clamp(0, 1 << 31),
        liked: !before.liked,
      );
    });
    try {
      final LikeResult r = await _api.toggleLike(postId);
      if (!mounted) return;
      final j = _posts.indexWhere((p) => p.postId == postId);
      if (j < 0) return; // 在途被重拉且原帖已不在新列表：静默丢弃
      setState(() {
        _posts[j] = _posts[j].copyWith(likeCount: r.likeCount, liked: r.liked); // 对账
      });
      // 反向广播（本页点赞 → 港口流/船长页等订阅方同步；详情页已有同款链路）
      kLikeChangedSignal.add(LikeChangedEvent(postId, r.likeCount, r.liked));
    } on ApiException catch (e) {
      if (!mounted) return;
      _rollbackLike(postId, before,
          toast: e.code == 401 ? '登录已失效，请重新登录' : e.message);
    } catch (_) {
      if (!mounted) return;
      _rollbackLike(postId, before, toast: '网络异常，请稍后再试');
    } finally {
      _likeBusy.remove(postId);
    }
  }

  /// 失败回滚：按 postId 重查。仅当该帖仍处于乐观态（liked 已翻转且未被
  /// 重拉覆盖）才恢复原值并 toast；已被重拉为服务端真值则静默不动
  /// （写旧快照反而会把重拉后的正确状态污染回旧值）。
  void _rollbackLike(int postId, CloudPost before, {required String toast}) {
    final j = _posts.indexWhere((p) => p.postId == postId);
    if (j < 0) return; // 原帖已不在列表：静默
    final cur = _posts[j];
    if (cur.liked == before.liked) return; // 非乐观态（已被重拉覆盖）：静默
    setState(() {
      _posts[j] = cur.copyWith(likeCount: before.likeCount, liked: before.liked);
    });
    _toast(toast);
  }

  /// 详情页等其他入口点赞 → 本列表按 postId 精确同步（幂等，不再调接口）
  void _onLikeChanged(LikeChangedEvent e) {
    final i = _posts.indexWhere((p) => p.postId == e.postId);
    if (i < 0) return;
    setState(() {
      _posts[i] = _posts[i].copyWith(likeCount: e.likeCount, liked: e.liked);
    });
  }

  // ── 关注 / 取关（FollowState 全局联动：详情页/主页双向实时同步）──
  //
  // 乐观更新：点击即时翻转按钮状态并本地 ±1 粉丝数。移动网络下 POST 可能
  // 迟滞数秒乃至更久（服务端已实测秒回，延迟发生在端侧链路），若等回包才刷
  // 新，用户在迟滞窗口内下拉刷新会拉到旧粉丝数——即"关注后刷新不变"假象。
  // 回包成功后静默重拉一次 profile 以服务端真值对账；失败回滚本地状态并 toast。
  Future<void>? _pendingToggle; // 在途关注/取关请求（下拉刷新需先等它落地）

  Future<void> _toggleFollow() async {
    if (_followBusy) return;
    if (!SessionStore.instance.hasToken) {
      _toast('请先登录后再关注其他船长');
      return;
    }
    final bool before =
        FollowState.instance.of(widget.uid) ?? (_profile?.following ?? false);
    final bool after = !before;
    _followBusy = true;
    // ① 乐观更新（按钮经 FollowState.notifyListeners 即时重建）
    FollowState.instance.set(widget.uid, after);
    _applyLocalFollowers(after ? 1 : -1);
    final op = () async {
      try {
        await FollowState.instance.toggle(widget.uid); // 服务端真值写入 cache
        if (!mounted) return;
        await _loadProfile(silent: true); // ② 服务端真值对账（粉丝数/按钮状态）
      } on ApiException catch (e) {
        if (!mounted) return;
        // ③ 失败回滚乐观状态
        FollowState.instance.set(widget.uid, before);
        _applyLocalFollowers(after ? -1 : 1);
        _toast(e.code == 401 ? '登录已失效，请重新登录' : e.message);
      } catch (_) {
        if (!mounted) return;
        FollowState.instance.set(widget.uid, before);
        _applyLocalFollowers(after ? -1 : 1);
      }
    }();
    _pendingToggle = op;
    try {
      await op;
    } finally {
      if (identical(_pendingToggle, op)) _pendingToggle = null;
      _followBusy = false;
    }
  }

  /// 本地乐观调整粉丝数（不触发网络）
  void _applyLocalFollowers(int delta) {
    final p = _profile;
    if (p == null) return;
    setState(() {
      _profile = p.withFollowers(p.stats.followers + delta);
    });
  }

  // ── 拉黑（···菜单 → 标准二次确认弹窗）──
  Future<void> _block() async {
    final ok = await showBlockConfirmDialog(context);
    if (ok != true) return;
    if (!SessionStore.instance.hasToken) {
      _toast('请先登录后再操作');
      return;
    }
    try {
      await _api.blockUser(widget.uid);
      if (!mounted) return;
      _toast('已拉黑，对方内容将不再展示');
      Navigator.of(context).pop();
    } on ApiException catch (e) {
      if (!mounted) return;
      _toast(e.message);
    }
  }

  // ── 举报（无需二次确认，直接触发流程；type=user 举报该用户）──
  Future<void> _reportUser() async {
    final reason = await _askText('举报该船长', '填写举报原因（≤200 字）');
    if (reason == null || reason.trim().isEmpty) return;
    try {
      final r = await _api.submitReport(
        type: 'user',
        targetId: widget.uid,
        reason: reason.trim(),
      );
      if (!mounted) return;
      _toast(r.duplicated ? '您已提交过举报，正在人工审核中' : '举报已提交，等待人工审核');
    } on ApiException catch (e) {
      if (!mounted) return;
      _toast(e.message);
    }
  }

  // ── ··· 菜单（举报/拉黑/取消；拉黑弹专属二次确认）──
  Future<void> _showMoreMenu() async {
    final action = await showMoreActionsSheet(
      context,
      nickname: _profile?.displayName ?? '该船长',
    );
    if (!mounted || action == null) return;
    if (action == 'report') {
      await _reportUser();
    } else if (action == 'block') {
      await _block();
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
          content: Text(msg, style: const TextStyle(color: AppColors.textPrimary, fontSize: 13)),
          backgroundColor: AppColors.cardSolid,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(milliseconds: 1200)),
    );
  }

  Future<String?> _askText(String title, String hint) {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.deep,
        title: Text(title, style: const TextStyle(color: AppColors.textPrimary, fontSize: 16)),
        content: TextField(
          controller: ctrl,
          maxLength: 200,
          autofocus: true,
          style: const TextStyle(color: AppColors.textPrimary),
          decoration: InputDecoration(hintText: hint, hintStyle: const TextStyle(color: AppColors.textHint)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
          TextButton(
            onPressed: () => Navigator.pop(context, ctrl.text),
            child: const Text('提交', style: TextStyle(color: AppColors.gold)),
          ),
        ],
      ),
    );
  }

  // ── UI ─────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.abyss,
      body: SafeArea(
        child: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    return Column(children: [
      _buildTopBar(),
      Expanded(child: _buildContent()),
    ]);
  }

  Widget _buildTopBar() {
    // 整条顶栏点击回顶（大厂惯例：微博/小红书同款）：
    // 外层 GestureDetector 盖满全宽全高（含上下 padding）；
    // 返回键为内层全高热区（方案 A，含上下 padding 条），图标近旁不误触回顶；
    // 右侧 48dp 配重保留（标题视觉居中依赖它），划进热区消除点击死角。
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _scrollToTop,
      child: SizedBox(
        height: 60,
        child: Row(children: [
          // 返回：全高热区贴左缘（原 8dp 边缘死角修复），
          // 图标 Padding(left:8) 补偿，视觉位置与原 IconButton 居中一致
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => Navigator.pop(context),
            child: const SizedBox(
              width: 56,
              height: double.infinity,
              child: Center(
                child: Padding(
                  padding: EdgeInsets.only(left: 8),
                  child: Icon(Icons.arrow_back_ios, size: 20),
                ),
              ),
            ),
          ),
          Expanded(
            child: Row(children: [
              Expanded(
                child: Center(
                  child: Text('船长主页 · PROFILE',
                      style: AppTypography.titleZh.copyWith(fontSize: 15)),
                ),
              ),
              const SizedBox(width: 56),
            ]),
          ),
        ]),
      ),
    );
  }

  /// 点顶栏标题平滑回顶：无附着（加载中/错误态）静默跳过。
  void _scrollToTop() {
    if (!_scrollCtrl.hasClients) return;
    _scrollCtrl.animateTo(0,
        duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
  }

  Widget _buildContent() {
    if (_loadingProfile) {
      return const Center(child: CircularProgressIndicator(color: AppColors.gold));
    }
    if (_fatal != null || _profile == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('🌫️', style: TextStyle(fontSize: 44)),
            Text(_fatal ?? '加载失败', style: AppTypography.bodySub),
          ],
        ),
      );
    }
    final p = _profile!;
    // 下拉刷新：重拉主页资料 + 日志列表，评论/点赞计数与详情、港口口径对齐
    return RefreshIndicator(
      color: AppColors.gold,
      backgroundColor: AppColors.deep,
      onRefresh: _onRefresh,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        controller: _scrollCtrl,
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 60),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHero(p),
            // v2.9.11 账号注销：closed 用户主页无关注/发消息/··· 操作行（统计已由后端清零）
            if (!p.isSelf && !p.closed) _buildActionRow(p),
            const SizedBox(height: 14),
            ProfileStatsGrid(
              stats: p.stats,
              onFollowingTap: () => _openFollowList(p, false),
              onFollowersTap: () => _openFollowList(p, true),
            ),
            const SizedBox(height: 4),
            ProfileSectionTitle('征服证书 · Certificates'),
            ProfileCertGallery(certificates: p.certificates, badge: _badge, badgeIsSelf: false),
            _buildPostsSection(p),
          ],
        ),
      ),
    );
  }

  /// 下拉刷新：清空日志列表重拉 + 重拉主页资料。
  /// 若有关注/取关请求在途（网络迟滞），先等它落地再拉——防止拉到旧粉丝数。
  Future<void> _onRefresh() async {
    setState(() {
      _posts.clear();
      _reachedEnd = false;
      _loadingPosts = true;
    });
    final pending = _pendingToggle;
    if (pending != null) {
      try {
        await pending;
      } catch (_) {// 对账失败不阻塞刷新（_loadProfile 会再拉一次真值）
      }
    }
    await Future.wait([_loadProfile(), _loadPostsFirst()]);
  }

  // ── 头像区：圆形头像 + 昵称 + 航级标签占位 + 简介 ──
  Widget _buildHero(CloudUserProfile p) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [AppColors.goldLight, AppColors.copper],
            ),
            border: Border.all(color: const Color(0x99E8B84A), width: 2),
            boxShadow: const [
              BoxShadow(color: Color(0x66000000), blurRadius: 16, offset: Offset(0, 6)),
            ],
          ),
          child: ClipOval(
            child: UserAvatar(avatar: p.avatar, fallbackText: p.displayName, size: 68, fontSize: 32),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 昵称 + 航级标签（开关关闭 → showSailLevelTag=false → 完全不渲染）
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Text(p.displayName,
                      style: const TextStyle(
                          fontSize: 19, fontWeight: FontWeight.w800,
                          color: Color(0xFFF4FAFF), letterSpacing: 1)),
                  if (p.showSailLevelTag && p.sailLevel != null)
                    SailLevelTag(text: p.sailLevel!),
                ],
              ),
              if (p.bio != null && p.bio!.trim().isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(p.bio!,
                    style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5, height: 1.5)),
              ],
            ],
          ),
        ),
      ],
    );
  }

  // ── 操作按钮行：关注/已关注 + 发消息 + ···（自身预览不显示）──
  Widget _buildActionRow(CloudUserProfile p) {
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Row(
        children: [
          // 关注/已关注（金色主按钮，视觉与现有金色按钮统一）
          Expanded(
            child: AnimatedBuilder(
              animation: FollowState.instance,
              builder: (context, _) {
                final following = FollowState.instance.of(p.uid) ?? p.following;
                return GestureDetector(
                  onTap: _followBusy ? null : _toggleFollow,
                  child: Container(
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      gradient: following ? null : AppColors.btnGoldGradient,
                      color: following ? null : null,
                      borderRadius: BorderRadius.circular(999),
                      border: following
                          ? Border.all(color: AppColors.gold.withValues(alpha: 0.5))
                          : null,
                    ),
                    child: following
                        ? const Text('已关注',
                            style: TextStyle(color: AppColors.gold, fontSize: 14, fontWeight: FontWeight.w700))
                        : const Text('关注',
                            style: TextStyle(color: AppColors.goldBtnText, fontSize: 14, fontWeight: FontWeight.w800)),
                  ),
                );
              },
            ),
          ),
          const SizedBox(width: 10),
          // 发消息 → 进入与该用户的私信会话页（后端 POST /api/user/dm + GET /api/user/dm/:uid/messages）
          Expanded(
            child: GestureDetector(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => DmChatPage(
                    peerId: p.uid,
                    peerNickname: p.nickname ?? '船长${p.uid}',
                  ),
                ),
              ),
              child: Container(
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: AppColors.cardBorder),
                  boxShadow: AppColors.cardShadow,
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x8C123A6B), Color(0xB30A1F3D)],
                  ),
                ),
                child: const Text('发消息',
                    style: TextStyle(color: AppColors.textPrimary, fontSize: 14, fontWeight: FontWeight.w600)),
              ),
            ),
          ),
          const SizedBox(width: 10),
          // ··· 更多（举报/拉黑）
          GestureDetector(
            onTap: _showMoreMenu,
            child: Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: AppColors.cardBorder),
                boxShadow: AppColors.cardShadow,
              ),
              child: const Text('···',
                  style: TextStyle(color: AppColors.foam, fontSize: 16, fontWeight: FontWeight.w800)),
            ),
          ),
        ],
      ),
    );
  }

  void _openFollowList(CloudUserProfile p, bool followers) {
    showFollowListSheet(context, uid: p.uid, isFollowers: followers);
  }

  // ── 航海日志：流式列表（无 Tab 栏；卡片样式与港口流完全一致）──
  Widget _buildPostsSection(CloudUserProfile p) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ProfileSectionTitle('航海日志 · SAIL LOG'),
        if (_loadingPosts)
          const Padding(
            padding: EdgeInsets.all(20),
            child: Center(child: CircularProgressIndicator(color: AppColors.gold)),
          )
        else if (_posts.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: Text('这片海域还很安静，还没有留下航海日志',
                  style: TextStyle(color: AppColors.textTertiary, fontSize: 13)),
            ),
          )
        else ...[
          ..._posts.map((post) => CloudPostCard(
                post: post,
                onAvatarTap: (author) => _openProfile(author.uid),
                onTapLike: () => _toggleLike(post.postId),
              )),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Center(
              child: Text(
                _loadingMore
                    ? '正在打捞更多日志…'
                    : _reachedEnd
                        ? '已经到底啦 · 共 $_postsTotal 条'
                        : '',
                style: const TextStyle(fontSize: 11, color: AppColors.textTertiary),
              ),
            ),
          ),
        ],
      ],
    );
  }

  void _openProfile(int uid) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => UserProfilePage(uid: uid)),
    );
  }
}
