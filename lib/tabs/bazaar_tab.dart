import 'dart:async';

import 'package:flutter/material.dart';

import '../data/data_store_provider.dart';
import '../services/cloud_api.dart';
import '../services/cloud_models.dart';
import '../services/dm_notify_service.dart';
import '../services/session_store.dart';
import '../services/sticker_manifest.dart';
import '../theme/colors.dart';
import '../data/seed_data.dart';
import '../pages/auth_page.dart';
import '../pages/dm_conversations_page.dart';
import '../pages/group_page.dart';
import '../pages/notification_list_page.dart';

/// 闹市 Tab — 消息中心横向快捷入口（v2.9.9）+ 岛屿社群 + 同好酒馆
/// 入口栏仅登录态渲染（未登录整体隐藏）；未读角标实时同步 4 类互动通知，
/// 私信角标 = 会话列表未读总和。岛屿社群/同好酒馆原有列表逻辑零改动。
///
/// v3.x 角标聚合轮询（不做 WebSocket 的低风险增量）：
/// - 角标统一走 GET /api/user/badge 单接口（5 类通知 + 私信 + 各群未读）
/// - Tab 存活期间 30s 轮询一次，**只更新红点**，不刷新社群列表预览/时间
/// - App 退后台停轮询，回前台立即拉一次并恢复
/// - 轮询失败静默，保留旧角标数字
/// - 社群列表主体仅在进入页面 / 下拉刷新 / 子页返回时更新
class BazaarTab extends StatefulWidget {
  const BazaarTab({super.key});

  @override
  State<BazaarTab> createState() => _BazaarTabState();
}

class _BazaarTabState extends State<BazaarTab> with WidgetsBindingObserver {
  final CloudApi _api = CloudApi.instance;
  DataStore? _boundStore;
  CloudUnreadCounts _unread = const CloudUnreadCounts();
  int _dmUnread = 0;
  List<CloudGroupEntry>? _cloudGroups; // 登录态云端群列表（含未读/最新消息）；null=未登录降级 seed
  Timer? _badgePoll; // 30s 角标轮询（只更红点不动列表）

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshUnread();
    _startBadgePoll();
    // v2.9.13 bug1a：私信未读改由 DmNotifyService 全局轮询广播（20s 一跳，
    // 不再依赖本 Tab 重进刷新）；notifier 变化即时联动角标
    DmNotifyService.instance.dmUnread.addListener(_onDmUnread);
  }

  // ── 角标轮询（v3.x）：后台停 / 前台恢复并立即拉一次 ──
  void _startBadgePoll() {
    _badgePoll ??= Timer.periodic(const Duration(seconds: 30), (_) => _pollBadges());
  }

  void _stopBadgePoll() {
    _badgePoll?.cancel();
    _badgePoll = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (mounted) _pollBadges(); // 回前台立即刷新角标
      _startBadgePoll();
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _stopBadgePoll();
    }
  }

  /// 30s 轮询：badge 单接口 → 更新 5 卡 + 私信 + 各群条目红点。
  /// 不拉 /api/group/list——预览文案/时间在停留期间不自动变动。
  Future<void> _pollBadges() async {
    if (!SessionStore.instance.hasToken) return;
    try {
      final badge = await _api.fetchBadgeSummary();
      if (!mounted) return;
      setState(() {
        _unread = CloudUnreadCounts(
          likePost: badge.likePost,
          likeComment: badge.likeComment,
          reply: badge.reply,
          mention: badge.mention,
          comment: badge.comment,
        );
        _dmUnread = badge.dmTotal;
        final groups = _cloudGroups;
        if (groups != null) {
          _cloudGroups = groups
              .map((g) => g.withUnread(badge.groupUnread[g.groupId] ?? g.unread))
              .toList();
        }
      });
    } on ApiException {
      // 静默：保留旧角标，下轮重试
    } catch (_) {
      // 非预期异常同样静默（轮询不弹窗）
    }
  }

  void _onDmUnread() {
    if (mounted) setState(() => _dmUnread = DmNotifyService.instance.dmUnread.value);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 登录/登出（DataStore notify）→ 重新加载未读（未登录时入口栏整体隐藏）
    final store = DataStoreProvider.of(context);
    if (_boundStore != store) {
      _boundStore?.removeListener(_onStoreChanged);
      _boundStore = store;
      store.addListener(_onStoreChanged);
      _refreshUnread();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _badgePoll?.cancel();
    _boundStore?.removeListener(_onStoreChanged);
    DmNotifyService.instance.dmUnread.removeListener(_onDmUnread);
    super.dispose();
  }

  void _onStoreChanged() {
    if (mounted) _refreshUnread();
  }

  /// 全量刷新：badge 聚合（全部角标）+ 群列表（预览/最新消息/成员数）。
  /// 触发点：进入页面 / 登录态变化 / 下拉刷新 / 子页（群聊/通知/私信）返回。
  /// badge 成功而列表拉取失败 → 旧列表保留，仅映射更新红点（不清空）。
  Future<void> _refreshUnread() async {
    if (!SessionStore.instance.hasToken) {
      if (mounted) setState(() => _cloudGroups = null);
      return; // 未登录不发请求（群列表降级 seed 渲染）
    }
    try {
      final badge = await _api.fetchBadgeSummary();
      List<CloudGroupEntry>? groups;
      try {
        groups = await _api.fetchGroups(); // 社群列表数据源（预览/未读/最新消息）
      } on ApiException {
        // 列表拉取失败降级：保留旧列表，badge 角标照常生效
      }
      if (!mounted) return;
      setState(() {
        _unread = CloudUnreadCounts(
          likePost: badge.likePost,
          likeComment: badge.likeComment,
          reply: badge.reply,
          mention: badge.mention,
          comment: badge.comment,
        );
        _dmUnread = badge.dmTotal;
        if (groups != null) {
          _cloudGroups = groups;
        } else {
          _cloudGroups = _cloudGroups
              ?.map((g) => g.withUnread(badge.groupUnread[g.groupId] ?? g.unread))
              .toList();
        }
      });
    } on ApiException {
      // 角标拉取失败静默（下次 store 通知/下拉/轮询再试）
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = DataStoreProvider.of(context);

    // v2.9.10 群列表数据源：登录 → 云端（未读角标/最新消息）；未登录 → seed 降级（UI 布局不变）
    final List<CloudGroupEntry>? cloud = store.isLoggedIn ? _cloudGroups : null;
    final List<CloudGroupEntry> islandCloud =
        cloud?.where((g) => g.groupType == 'island').toList() ?? const [];
    final List<CloudGroupEntry> tavernCloud =
        cloud?.where((g) => g.groupType == 'tavern').toList() ?? const [];
    final islandGroups = islandCloud.isNotEmpty
        ? null
        : groups.where((g) => g.cat == 'island').toList();
    final tavernGroups = tavernCloud.isNotEmpty
        ? null
        : groups.where((g) => g.cat == 'club').toList();

    // v3.x 下拉刷新：社群列表预览 + 全部角标一次同步更新（停留期间仅角标轮询，列表不自动变）
    return RefreshIndicator(
      color: AppColors.gold,
      backgroundColor: AppColors.cardSolid,
      onRefresh: _refreshUnread,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(), // 内容不满屏也允许下拉
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 100),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── v2.9.9 消息中心横向快捷入口（未登录整体隐藏，不渲染）──
          if (store.isLoggedIn) ...[
            _buildMsgCenter(),
            const SizedBox(height: 6),
          ],
          // ── v2.9.10 岛屿社群（云端群聊数据源）──
          const _SectionTitle('岛屿社群 · Island Crews'),
          if (islandGroups != null)
            ...islandGroups.map((g) => _GroupItem(
                  group: g,
                  onTap: () => _openGroupEntry(context, seed: g),
                ))
          else
            ...islandCloud.map((g) => _CloudGroupItem(
                  group: g,
                  onTap: () => _openGroupEntry(context, cloud: g),
                )),
          // ── 同好酒馆 ──
          const _SectionTitle('同好酒馆 · Taverns'),
          if (tavernGroups != null)
            ...tavernGroups.map((g) => _GroupItem(
                  group: g,
                  onTap: () => _openGroupEntry(context, seed: g),
                ))
          else
            ...tavernCloud.map((g) => _CloudGroupItem(
                  group: g,
                  onTap: () => _openGroupEntry(context, cloud: g),
                )),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: Text(
                '点击群名进入群聊 · 与船员们交流',
                style: TextStyle(
                  fontSize: 11,
                  color: AppColors.textTertiary,
                  letterSpacing: 1,
                ),
              ),
            ),
          ),
        ],
        ),
      ),
    );
  }

  /// 进群入口：登录直接进群聊（免邀请/申请/审核）；未登录唤起登录引导
  Future<void> _openGroupEntry(BuildContext context, {CloudGroupEntry? cloud, Group? seed}) async {
    final store = DataStoreProvider.of(context);
    if (!store.isLoggedIn) {
      final BuildContext navCtx = Navigator.of(context).context;
      final go = await showDialog<bool>(
        context: navCtx,
        builder: (_) => AlertDialog(
          backgroundColor: AppColors.cardSolid,
          title: const Text(
            '需要登船',
            style: TextStyle(color: AppColors.gold, fontSize: 16, fontWeight: FontWeight.bold),
          ),
          content: const Text(
            '登录后即可进入群聊，与船员们交流',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 13, height: 1.6),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(navCtx, false),
              child: const Text('取消', style: TextStyle(color: AppColors.textSecondary)),
            ),
            TextButton(
              onPressed: () => Navigator.pop(navCtx, true),
              child: const Text('去登录', style: TextStyle(color: AppColors.gold)),
            ),
          ],
        ),
      );
      if (go == true && navCtx.mounted) {
        await Navigator.of(navCtx).push(
          MaterialPageRoute(builder: (_) => const AuthPage()),
        );
        _refreshUnread();
      }
      return;
    }
    final groupId = cloud?.groupId ?? _seedToCloudId(seed!.id);
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => GroupPage(groupId: groupId)),
    );
    _refreshUnread(); // 群聊返回 → 刷新未读角标/最新消息
  }

  /// seed 群 id（g-qingxin 等）→ 云端固定群 id（g001-g006）
  String _seedToCloudId(String seedId) {
    const map = {
      'g-qingxin': 'g001',
      'g-jieyan': 'g002',
      'g-jianshen': 'g003',
      'g-zaoshui': 'g004',
      'g-emotion': 'g005',
      'g-ai': 'g006',
    };
    return map[seedId] ?? seedId;
  }

  // ── 消息中心横向快捷入口栏（v2.0.7：「评论回复」+「收到评论」合并为单一
  // 「评论回复」入口（对齐主流产品消息归类）——未读数两类合并计算，列表页
  // 聚合展示并按条目自身 type 区分来源；数据/推送/后端存储零改动。5 卡一行均分）──
  Widget _buildMsgCenter() {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Row(
        children: [
          _entry('日志获赞', _unread.likePost, _likeHeartIcon, onTap: () => _openList('like_post')),
          const SizedBox(width: 8),
          _entry('评论获赞', _unread.likeComment, _likeCommentIcon, onTap: () => _openList('like_comment')),
          const SizedBox(width: 8),
          // 评论回复（合并入口）：别人回复我的评论 + 别人评论我的帖子
          _entry('评论回复', _unread.reply + _unread.comment, _replyIcon, onTap: () => _openList('reply')),
          const SizedBox(width: 8),
          _entry('转发与@', _unread.mention, _mentionIcon, onTap: () => _openList('mention')),
          const SizedBox(width: 8),
          _entry('私信', _dmUnread, _dmIcon, onTap: _openDm),
        ],
      ),
    );
  }

  void _openList(String type) {
    Navigator.of(context)
        .push(MaterialPageRoute(
          builder: (_) => NotificationListPage(type: type, onChanged: _refreshUnread),
        ))
        .whenComplete(_refreshUnread);
  }

  void _openDm() {
    Navigator.of(context)
        .push(MaterialPageRoute(
          builder: (_) => DmConversationsPage(onChanged: _refreshUnread),
        ))
        .whenComplete(_refreshUnread);
  }

  /// 单个入口卡片：图标在上（右上角未读角标）、文字在下
  Widget _entry(String label, int count, Widget icon, {required VoidCallback onTap}) {
    return Expanded(
      child: Material(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.cardBorder),
              boxShadow: AppColors.cardShadow,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    icon,
                    if (count > 0)
                      Positioned(
                        right: -8,
                        top: -6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                          constraints: const BoxConstraints(minWidth: 16),
                          decoration: BoxDecoration(
                            color: AppColors.coral,
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Text(
                            count > 99 ? '99+' : '$count',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white, fontSize: 9, height: 1.3),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: AppColors.textPrimary)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── 5 类图标（统一线性风格，线条粗细一致）──────────────────
  Widget _iconWrap(Widget child) => SizedBox(
        width: 30,
        height: 30,
        child: Center(child: child),
      );

  /// 日志获赞：红心（线性）
  Widget get _likeHeartIcon => _iconWrap(
        const Icon(Icons.favorite_border, size: 24, color: AppColors.coral),
      );

  /// 评论获赞：对话气泡内嵌红心（独立矢量图标，不拼接符号）
  Widget get _likeCommentIcon => _iconWrap(
        SizedBox(
          width: 24,
          height: 24,
          child: Stack(
            alignment: Alignment.center,
            children: [
              const Icon(Icons.chat_bubble_outline, size: 24, color: Color(0xFFE5EFFA)),
              Positioned(
                top: 7,
                child: Icon(Icons.favorite,
                    size: 10, color: AppColors.coral, shadows: [
                  Shadow(
                      color: AppColors.abyss.withValues(alpha: 0.9),
                      blurRadius: 2),
                ]),
              ),
            ],
          ),
        ),
      );

  /// 评论回复：对话框（线性）——合并入口后统一图标（原「收到评论」气泡+笔图标已删）
  Widget get _replyIcon => _iconWrap(
        const Icon(Icons.chat_bubble_outline, size: 24, color: Color(0xFFE5EFFA)),
      );

  /// 被@提及：@ 符号（线性文字图标）
  Widget get _mentionIcon => _iconWrap(
        const Text('@',
            style: TextStyle(
                fontSize: 20, color: Color(0xFFE5EFFA), fontWeight: FontWeight.w600)),
      );

  /// 私信：纸飞机（线性）
  Widget get _dmIcon => _iconWrap(
        const Icon(Icons.send_outlined, size: 22, color: Color(0xFFE5EFFA)),
      );
}

/// H5 .section-title — flex 居中，两侧渐变线，金色 Cinzel 字体
class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 10),
      child: Row(
        children: [
          Expanded(child: _gradientLine()),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              text,
              style: const TextStyle(
                fontFamily: 'Cinzel',
                fontSize: 12,
                letterSpacing: 3,
                color: AppColors.gold,
              ),
            ),
          ),
          Expanded(child: _gradientLine()),
        ],
      ),
    );
  }

  Widget _gradientLine() => Container(
        height: 1,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [
              Color(0x00E8B84A),
              AppColors.goldHalf,
              Color(0x00E8B84A),
            ],
            stops: [0, 0.5, 1],
          ),
        ),
      );
}

/// H5 .grp-item — flex 行，avatar + body + badge
class _GroupItem extends StatelessWidget {
  final Group group;
  final VoidCallback onTap;
  const _GroupItem({required this.group, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.cardBorder),
              boxShadow: AppColors.cardShadow,
            ),
            child: Row(
              children: [
                // .grp-avatar 46×46 圆角12 渐变 135deg ocean→#0F6E56
                Container(
                  width: 46,
                  height: 46,
                  decoration: const BoxDecoration(
                    borderRadius: BorderRadius.all(Radius.circular(12)),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF123A6B), Color(0xFF0F6E56)],
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(group.avatar, style: const TextStyle(fontSize: 22)),
                ),
                const SizedBox(width: 12),
                // .grp-body flex:1
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // .grp-head space-between
                      Row(
                        children: [
                          // .grp-name 14px 500 #EAF2FF ellipsis
                          Expanded(
                            child: Text(
                              group.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                          // .grp-time 11px sub margin-left:8
                          Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: Text(
                              group.time,
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.textTertiary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      // .grp-last 12px sub ellipsis
                      Text(
                        group.last,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                // .grp-badge coral 圆点
                if (group.badge > 0) ...[
                  const SizedBox(width: 8),
                  Container(
                    constraints: const BoxConstraints(minWidth: 20),
                    height: 20,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    decoration: BoxDecoration(
                      color: AppColors.coral,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      group.badge > 99 ? '99+' : '${group.badge}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// v2.9.10 云端群条目（布局与 _GroupItem 一致；数据=接口：最新消息摘要+相对时间+
/// 未读数字角标在时间右侧；memberCount 由接口动态统计）
class _CloudGroupItem extends StatelessWidget {
  final CloudGroupEntry group;
  final VoidCallback onTap;
  const _CloudGroupItem({required this.group, required this.onTap});

  String _timeLabel(int? ms) {
    if (ms == null) return '';
    final t = DateTime.fromMillisecondsSinceEpoch(ms);
    final diff = DateTime.now().difference(t);
    if (diff.inMinutes < 1) return '刚刚';
    if (diff.inMinutes < 60) return '${diff.inMinutes} 分钟前';
    if (diff.inHours < 24) return '${diff.inHours} 小时前';
    if (diff.inDays < 30) return '${diff.inDays} 天前';
    return '${t.month}-${t.day}';
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.cardBorder),
              boxShadow: AppColors.cardShadow,
            ),
            child: Row(
              children: [
                // .grp-avatar 46×46 圆角12 渐变 135deg ocean→#0F6E56
                Container(
                  width: 46,
                  height: 46,
                  decoration: const BoxDecoration(
                    borderRadius: BorderRadius.all(Radius.circular(12)),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF123A6B), Color(0xFF0F6E56)],
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(group.avatar, style: const TextStyle(fontSize: 22)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              group.groupName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                          // 时间（右侧接未读角标，截图样式）
                          Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: Text(
                              _timeLabel(group.lastAt),
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.textTertiary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        group.lastContent.isEmpty
                            ? '${group.memberCount} 名船员 · 等待第一条消息'
                            // v3.x sticker/image JSON 友好化：表情→【文案】、图片→[图片]，文本原样
                            : friendlyGroupPreview(group.lastContent),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                // 未读数字角标（时间右侧）
                if (group.unread > 0) ...[
                  const SizedBox(width: 8),
                  Container(
                    constraints: const BoxConstraints(minWidth: 20),
                    height: 20,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    decoration: BoxDecoration(
                      color: AppColors.coral,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      group.unread > 99 ? '99+' : '${group.unread}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
