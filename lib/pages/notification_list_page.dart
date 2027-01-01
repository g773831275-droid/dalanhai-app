import 'package:flutter/material.dart';

import '../services/cloud_api.dart';
import '../services/cloud_models.dart';
import '../services/notification_cache.dart';
import '../services/social_state.dart';
import '../theme/colors.dart';
import '../widgets/alert_toast.dart';
import 'cloud_post_detail_page.dart';
import '../widgets/user_avatar.dart';

/// 消息列表页（v2.9.9 消息中心，4 类共用）：
/// 日志获赞 / 评论获赞 / 评论回复 / 被@提及
/// v3.x badge v2 新增虚拟合并入口 'likes'（赞与收藏：like_post+like_comment
/// 并发拉取合并，收藏未读为水位计数无列表、只并入闹市角标数字）
/// - like 类按 (postId/commentId) 聚合：「磐石、南十字等4人点赞了你的航海日志」
/// - reply/mention 逐条展示；条目只承载头像+昵称+动作文案，无日志预览图
/// - 点击条目 → 标记已读 → 跳日志详情（like_post 定位主体，其余定位评论）
/// - AppBar 支持一键标记该分类全部已读；空态「暂无消息，等待船员互动」
class NotificationListPage extends StatefulWidget {
  const NotificationListPage({super.key, required this.type, this.onChanged});

  final String type; // like_post / like_comment / reply / mention

  /// 未读变化回调（闹市入口栏角标同步）
  final VoidCallback? onChanged;

  @override
  State<NotificationListPage> createState() => _NotificationListPageState();
}

class _NotificationListPageState extends State<NotificationListPage> {
  final CloudApi _api = CloudApi.instance;
  final List<CloudNotification> _items = [];
  bool _loading = true;
  bool _marking = false;
  bool _busy = false; // 单条跳转防重复
  int? _uid; // 缓存键（uid+type 分 key，换号不可见）

  String get _typeTitle {
    switch (widget.type) {
      case 'like_post':
        return '日志获赞';
      case 'like_comment':
        return '评论获赞';
      case 'likes':
        return '赞与收藏'; // v3.x badge v2 合并入口：日志获赞 + 评论获赞（收藏未读并入角标数）
      case 'reply':
        return '评论回复';
      case 'comment':
        return '收到评论'; // v2.9.19 他人直接评论我的帖子
      default:
        return '转发与@'; // v3.x：mention + forward（帖子被转发）合并入口
    }
  }

  @override
  void initState() {
    super.initState();
    _hydrate();
  }

  /// v2.9.14 水合优先：内存保活 → prefs 快照 → 毫秒级先渲染；
  /// 有数据时后台静默刷新（不转圈），无数据才走首拉转圈
  Future<void> _hydrate() async {
    try {
      _uid = await MeState.instance.uid();
    } on ApiException {
      _uid = 0;
    }
    List<CloudNotification>? cached;
    if (_uid != null && _uid! > 0) {
      cached = await NotificationCache.instance.notifSnap(_uid!, widget.type);
    }
    if (!mounted) return;
    final bool hasCache = cached != null && cached.isNotEmpty;
    if (hasCache) {
      setState(() {
        _items
          ..clear()
          ..addAll(cached!);
        _loading = false;
      });
    }
    _reload(silent: hasCache); // 保活≠不更新：进页面后台静默拉新，不挡屏
  }

  /// [silent] 已有内存/快照数据时为 true：不转圈、失败不清空不报错
  /// （阶段4：静默刷新失败不 toast、不清空，红点不受影响）
  ///
  /// v2.0.7 评论回复合并入口：type='reply' 时并发拉 reply + comment 两类
  /// （后端存储/接口零改动），合并按 id DESC 排序（notifications.id 全局
  /// 自增与时间同序）；条目来源由 CloudNotification.type 自身区分（见 _entryParts）。
  /// 缓存仍按 'reply' 键存合并快照（uid 分键，换号不可见）。
  Future<void> _reload({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final List<CloudNotification> list;
      if (widget.type == 'reply') {
        final rs = await Future.wait([
          _api.fetchNotifications(type: 'reply'),
          _api.fetchNotifications(type: 'comment'),
        ]);
        list = [...rs[0], ...rs[1]]
          ..sort((a, b) => b.id.compareTo(a.id)); // 新 → 旧
      } else if (widget.type == 'likes') {
        // v3.x badge v2 赞与收藏合并入口：并发拉 like_post + like_comment 两类
        // （同 reply 合并先例，后端存储/接口零改动）；收藏未读为水位计数无列表，
        // 只并入闹市角标数字。条目来源由 CloudNotification.type 自身区分。
        final rs = await Future.wait([
          _api.fetchNotifications(type: 'like_post'),
          _api.fetchNotifications(type: 'like_comment'),
        ]);
        list = [...rs[0], ...rs[1]]
          ..sort((a, b) => b.id.compareTo(a.id)); // 新 → 旧
      } else {
        list = await _api.fetchNotifications(type: widget.type);
      }
      if (!mounted) return;
      setState(() {
        // 阶段3退化合并：服务端全量列表 id 天然唯一（去重），id DESC 有序
        // （无 after 游标，after_id 增量留 TODO——notifications.id 全局自增）
        _items
          ..clear()
          ..addAll(list);
        _loading = false;
      });
      if (_uid != null && _uid! > 0) {
        await NotificationCache.instance.saveNotif(_uid!, widget.type, list);
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      if (silent && _items.isNotEmpty) {
        return; // SWR：保留快照/内存继续显示，不清空不报错
      }
      setState(() => _loading = false);
      showAlertToast(context, e.message);
    }
  }

  /// like 类聚合：按 postId（like_post）/ commentId（like_comment）分组，
  /// 新 → 旧排序；组内取最近 2 个昵称，其余「等N人」
  /// v3.x 'likes' 合并入口同走 like 聚合（like_post 行 commentId=null、
  /// like_comment 行 commentId 有值，联合键天然分组互不混淆）
  List<_Group> get _groups {
    if (widget.type != 'like_post' &&
        widget.type != 'like_comment' &&
        widget.type != 'likes') {
      return _items.map((n) => _Group(ids: [n.id], actors: [n], postId: n.postId, commentId: n.commentId)).toList();
    }
    final map = <String, _Group>{};
    for (final n in _items) {
      final key = '${n.postId ?? 0}:${n.commentId ?? 0}';
      final g = map.putIfAbsent(key, () => _Group(ids: [], actors: [], postId: n.postId, commentId: n.commentId));
      g.ids.add(n.id);
      g.actors.add(n);
    }
    final list = map.values.toList();
    list.sort((a, b) => b.actors.first.createdAt.compareTo(a.actors.first.createdAt));
    return list;
  }

  /// 聚合文案：「磐石、南十字等4人点赞了你的航海日志」/「磐石点赞了你的评论」
  /// 返回 (金色昵称部分, 动作文案部分)
  (String, String) _entryParts(_Group g) {
    final actors = g.actors;
    final n = actors.length;
    switch (widget.type) {
      case 'like_post':
      case 'like_comment':
      case 'likes':
        final names = actors.take(2).map((x) => x.actorNickname ?? '船长${x.actorId}').toList();
        final head = n <= 2 ? names.join('、') : '${names.join('、')}等$n人';
        // v3.x 'likes' 合并入口：按条目自身 type 区分文案（同 reply 合并先例）
        final action = actors.first.type == 'like_comment'
            ? '点赞了你的评论'
            : '点赞了你的航海日志';
        return (head, action);
      case 'reply':
        // v2.0.7 合并入口：按条目自身 type 区分来源（回复我的评论 / 评论我的帖子）
        return (actors.first.actorNickname ?? '船长${actors.first.actorId}',
            actors.first.type == 'comment' ? '评论了你的航海日志' : '回复了你的评论');
      case 'comment':
        return (actors.first.actorNickname ?? '船长${actors.first.actorId}', '评论了你的航海日志');
      default:
        // v3.x：mention 列表混排 forward（帖子被转发）——按条目自身 type 区分文案
        return (actors.first.actorNickname ?? '船长${actors.first.actorId}',
            actors.first.type == 'forward' ? '转发了你的航海日志' : '在评论中提到了你');
    }
  }

  String _timeLabel(int ms) {
    final t = DateTime.fromMillisecondsSinceEpoch(ms);
    final diff = DateTime.now().difference(t);
    if (diff.inMinutes < 1) return '刚刚';
    if (diff.inMinutes < 60) return '${diff.inMinutes}分钟前';
    if (diff.inHours < 24) return '${diff.inHours}小时前';
    if (diff.inDays < 30) return '${diff.inDays}天前';
    return '${t.month}月${t.day}日';
  }

  /// 已读上报 + 本地回写（内存与快照同步置 read，红点立即消失，
  /// 不等重拉也不被列表刷新阻塞——阶段4解耦）
  Future<void> _markRead(List<int> ids) async {
    if (ids.isEmpty) return;
    try {
      await _api.markNotificationsRead(ids);
      if (_uid != null && _uid! > 0) {
        await NotificationCache.instance
            .markNotifRead(_uid!, widget.type, ids.toSet());
      }
      if (mounted) {
        setState(() {
          for (var k = 0; k < _items.length; k++) {
            if (ids.contains(_items[k].id)) _items[k] = _items[k].withRead(true);
          }
        });
      }
      widget.onChanged?.call();
    } on ApiException {
      // 已读失败不影响跳转
    }
  }

  Future<void> _markAllRead() async {
    if (_marking) return;
    setState(() => _marking = true);
    try {
      // v2.0.7 合并入口：评论回复聚合两类 → 全部已读同步清 reply+comment 两类
      //（后端 read-all 按类型清零，保持存储/接口零改动）
      // v3.x 赞与收藏合并入口同理：同步清 like_post + like_comment 两类
      if (widget.type == 'reply') {
        await Future.wait([
          _api.markAllNotificationsRead('reply'),
          _api.markAllNotificationsRead('comment'),
        ]);
      } else if (widget.type == 'likes') {
        await Future.wait([
          _api.markAllNotificationsRead('like_post'),
          _api.markAllNotificationsRead('like_comment'),
        ]);
      } else {
        await _api.markAllNotificationsRead(widget.type);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: const Text('已全部标记为已读', style: TextStyle(color: AppColors.textPrimary, fontSize: 13)),
        backgroundColor: AppColors.cardSolid,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(milliseconds: 1200),
      ));
      // v2.9.14：全部已读本地回写（内存+快照全量置 read），不再全量重拉
      final allIds = _items.map((n) => n.id).toSet();
      if (_uid != null && _uid! > 0 && allIds.isNotEmpty) {
        await NotificationCache.instance.markNotifRead(_uid!, widget.type, allIds);
      }
      if (mounted) {
        setState(() {
          for (var k = 0; k < _items.length; k++) {
            _items[k] = _items[k].withRead(true);
          }
        });
      }
      widget.onChanged?.call();
    } on ApiException catch (e) {
      if (mounted) showAlertToast(context, e.message);
    } finally {
      if (mounted) setState(() => _marking = false);
    }
  }

  Future<void> _openTarget(_Group g) async {
    if (_busy) return;
    setState(() => _busy = true);
    // v2.0.7 跳转前校验目标评论/回复是否已被删除：
    // 借现有 GET /api/comments/:id/replies 当存在性探针（只读、游客可读、
    // 零后端改动）——评论/回复被删后 comments 表无行 → 404 → toast 终止跳转；
    // 其他异常（网络失败等）静默放行走原有定位逻辑（兜底：不弹多余提示不卡死）
    if (g.commentId != null && g.commentId! > 0) {
      try {
        await _api.fetchReplies(g.commentId!, page: 1, size: 1);
      } on ApiException catch (e) {
        if (e.code == 404) {
          if (mounted) {
            setState(() => _busy = false);
            // 确认不可访问 = 提示成立 → 完成已读闭环（2026-12-22 修复：
            // 此前提前 return 绕过 _markRead，红点恒亮）。
            // 复用正常路径同款接口/缓存/onChanged；_markRead 失败吞错且
            // 不写本地（服务端未读=本地未读，无假消红点）。
            final unreadIds =
                g.actors.where((n) => !n.read).map((n) => n.id).toList();
            await _markRead(unreadIds); // 空未读集合内部直接 return（幂等）
            if (!mounted) return;
            showAlertToast(context, '该评论已删除');
          }
          return;
        }
        // 非 404（网络/限流等）→ 静默放行，不拦截跳转
      }
    }
    final unreadIds = g.actors.where((n) => !n.read).map((n) => n.id).toList();
    await _markRead(unreadIds);
    try {
      final post = await _api.fetchPostDetail(g.postId ?? 0);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => CloudPostDetailPage(
          post: post,
          // like_post 定位日志主体；其余定位到对应评论
          initialCommentId: widget.type == 'like_post' ? null : g.commentId,
        ),
      ));
    } on ApiException catch (e) {
      if (mounted) showAlertToast(context, e.message);
    } catch (_) {
      if (mounted) showAlertToast(context, '日志不存在或已被删除');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        _reload(silent: true); // 从详情返回后台静默拉新（单条已读已本地回写，不挡屏）
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final groups = _groups;
    return Scaffold(
      backgroundColor: AppColors.abyss,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppColors.parchment),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(_typeTitle,
            style: const TextStyle(color: AppColors.textPrimary, fontSize: 17, fontWeight: FontWeight.w700)),
        centerTitle: true,
        actions: [
          TextButton(
            onPressed: _items.any((n) => !n.read) ? _markAllRead : null,
            child: Text('全部已读',
                style: TextStyle(
                    fontSize: 13,
                    color: _items.any((n) => !n.read) ? AppColors.gold : AppColors.textTertiary)),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.gold))
          : groups.isEmpty
              ? const Center(
                  child: Text('暂无消息，等待船员互动',
                      style: TextStyle(color: AppColors.textTertiary, fontSize: 13)))
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 40),
                  itemCount: groups.length,
                  separatorBuilder: (context, index) => const Divider(
                      height: 1, color: Color(0x1A7DC4FF)),
                  itemBuilder: (context, i) => _buildEntry(groups[i]),
                ),
    );
  }

  Widget _buildEntry(_Group g) {
    final first = g.actors.first;
    final hasUnread = g.actors.any((n) => !n.read);
    return InkWell(
      onTap: () => _openTarget(g),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        child: Row(
          children: [
            Stack(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration:
                      const BoxDecoration(shape: BoxShape.circle, color: AppColors.ocean),
                  alignment: Alignment.center,
                  child: UserAvatar(
                    avatar: first.actorAvatar,
                    fallbackText: first.actorNickname ?? '船长${first.actorId}',
                    size: 42,
                    fontSize: 16,
                  ),
                ),
                if (hasUnread)
                  Positioned(
                    right: 0,
                    top: 0,
                    child: Container(
                      width: 9,
                      height: 9,
                      decoration: const BoxDecoration(
                          shape: BoxShape.circle, color: AppColors.coral),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Builder(builder: (context) {
                          final (names, action) = _entryParts(g);
                          return Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: names,
                                  style: const TextStyle(
                                      color: AppColors.gold,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600),
                                ),
                                TextSpan(
                                  text: action,
                                  style: const TextStyle(
                                      color: AppColors.textPrimary, fontSize: 13),
                                ),
                              ],
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          );
                        }),
                      ),
                      const SizedBox(width: 8),
                      Text(_timeLabel(first.createdAt),
                          style: const TextStyle(color: AppColors.textTertiary, fontSize: 11)),
                    ],
                  ),
                  if (first.postExcerpt != null && first.postExcerpt!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(first.postExcerpt!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            const Text('›', style: TextStyle(fontSize: 16, color: AppColors.sub)),
          ],
        ),
      ),
    );
  }
}

/// like 类聚合分组（ids=组内通知 id 集合，actors=组内通知按新→旧）
class _Group {
  final List<int> ids;
  final List<CloudNotification> actors;
  final int? postId;
  final int? commentId;
  _Group({required this.ids, required this.actors, this.postId, this.commentId});
}
