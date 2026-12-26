import 'package:flutter/material.dart';

import '../services/cloud_api.dart';
import '../services/cloud_models.dart';
import '../services/social_state.dart';
import '../services/session_store.dart'; // hasToken（防御性判断）
import '../theme/colors.dart';
import '../theme/typography.dart';
import '../widgets/alert_toast.dart';
import '../widgets/share_sheet.dart';
import '../widgets/user_avatar.dart';

/// 帖子分享目标选择页（v3.x：分享面板【私信好友】/【群聊】两个真实入口共用）
///
/// - dmFriends：互关好友列表 = 我关注的人中 TA 也关注我的（following 分页
///   + isFollowMe 过滤），一次拉全（分页 50 拉到底）
/// - groups：闹市固定群列表（GET /api/group/list）
/// - 选中即发送 ShareSheet.shareTextOf(post) 文本（含标题/简介/帖子链接），
///   成功 toast「已发送给 xxx」/「已发送到 xxx 群」，失败 toast 重试
enum ShareTargetMode { dmFriends, groups }

class ShareTargetPickerPage extends StatefulWidget {
  const ShareTargetPickerPage({super.key, required this.post, required this.mode});

  final CloudPost post;
  final ShareTargetMode mode;

  @override
  State<ShareTargetPickerPage> createState() => _ShareTargetPickerPageState();
}

class _ShareTargetPickerPageState extends State<ShareTargetPickerPage> {
  final CloudApi _api = CloudApi.instance;
  final TextEditingController _searchCtrl = TextEditingController();

  bool _loading = true;
  String? _error;
  List<CloudUserEntry> _friends = const [];
  List<CloudGroupEntry> _groups = const [];

  String _sendingKey = ''; // 防连点（uid/groupId）

  bool get _isDm => widget.mode == ShareTargetMode.dmFriends;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (_isDm) {
        final myUid = await MeState.instance.uid();
        // 互关好友：following 全量分页 → isFollowMe 过滤（我关注 ∧ TA 关注我）
        final List<CloudUserEntry> mutual = [];
        int page = 1;
        while (true) {
          final r = await _api.fetchFollowing(myUid, page: page, size: 50);
          mutual.addAll(r.list.where((u) => u.isFollowMe));
          if (!r.hasMore || page > 40) break;
          page++;
        }
        if (!mounted) return;
        setState(() => _friends = mutual);
      } else {
        final r = await _api.fetchGroups();
        if (!mounted) return;
        setState(() => _groups = r);
      }
      setState(() => _loading = false);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.code == 401 ? '登录已失效，请重新登录' : e.message;
      });
    }
  }

  /// 发送私信（≤500 字校验由服务端兜底；分享文本远小于限制）
  Future<void> _sendDm(CloudUserEntry u) async {
    if (_sendingKey.isNotEmpty) return;
    setState(() => _sendingKey = 'dm:${u.uid}');
    try {
      await _api.sendDm(toUid: u.uid, content: ShareSheet.shareTextOf(widget.post));
      if (!mounted) return;
      Navigator.pop(context); // 发送成功回详情页
      showSuccessToast(context, '已发送给 ${u.nickname?.trim().isNotEmpty == true ? u.nickname!.trim() : '船长${u.uid}'}');
    } on ApiException catch (e) {
      if (!mounted) return;
      showAlertToast(context, e.code == 401 ? '登录已失效，请重新登录' : '发送失败，请稍后重试');
    } catch (_) {
      if (mounted) showAlertToast(context, '发送失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _sendingKey = '');
    }
  }

  /// 发送群消息（复用既有文本发送链路，走服务端内容审核）
  Future<void> _sendGroup(CloudGroupEntry g) async {
    if (_sendingKey.isNotEmpty) return;
    setState(() => _sendingKey = 'group:${g.groupId}');
    try {
      await _api.sendGroupMessage(g.groupId, ShareSheet.shareTextOf(widget.post));
      if (!mounted) return;
      Navigator.pop(context);
      showSuccessToast(context, '已发送到 ${g.groupName} 群');
    } on ApiException catch (e) {
      if (!mounted) return;
      showAlertToast(context, e.code == 401 ? '登录已失效，请重新登录' : '发送失败，请稍后重试');
    } catch (_) {
      if (mounted) showAlertToast(context, '发送失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _sendingKey = '');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.abyss,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        iconTheme: const IconThemeData(color: AppColors.textPrimary),
        title: Text(_isDm ? '选择好友' : '选择群聊',
            style: AppTypography.titleZh.copyWith(fontSize: 16)),
        centerTitle: true,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.gold))
          : _error != null
              ? _errorView()
              : Column(
                  children: [
                    // 搜索框（按昵称/uid 过滤）
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                      child: TextField(
                        controller: _searchCtrl,
                        onChanged: (_) => setState(() {}),
                        style: const TextStyle(
                            color: AppColors.textPrimary, fontSize: 13),
                        decoration: InputDecoration(
                          hintText: _isDm ? '搜索好友昵称' : '搜索群名',
                          hintStyle:
                              const TextStyle(color: AppColors.textHint, fontSize: 13),
                          prefixIcon: const Icon(Icons.search,
                              size: 20, color: AppColors.textHint),
                          filled: true,
                          fillColor: AppColors.card,
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    Expanded(child: _list()),
                  ],
                ),
      );
  }

  Widget _errorView() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(_error!,
              style: const TextStyle(color: AppColors.textSecondary, fontSize: 14)),
          const SizedBox(height: 12),
          TextButton(
            onPressed: _load,
            child: const Text('重试', style: TextStyle(color: AppColors.gold)),
          ),
        ],
      ),
    );
  }

  Widget _list() {
    if (_isDm) {
      if (!SessionStore.instance.hasToken) {
        return const Center(
            child: Text('请先登录',
                style: TextStyle(color: AppColors.textSecondary)));
      }
      final keyword = _searchCtrl.text.trim().toLowerCase();
      final items = _friends
          .where((u) =>
              keyword.isEmpty ||
              (u.nickname ?? '').toLowerCase().contains(keyword) ||
              '${u.uid}'.contains(keyword))
          .toList();
      if (items.isEmpty) {
        return const Center(
            child: Text(
                '暂无互关好友\n互关后即可通过私信分享航海日志',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textSecondary, fontSize: 13, height: 1.8)));
      }
      return ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (_, int i) {
          final u = items[i];
          final name =
              (u.nickname?.trim().isNotEmpty == true) ? u.nickname!.trim() : '船长${u.uid}';
          final busy = _sendingKey == 'dm:${u.uid}';
          return _Tile(
            avatar: UserAvatar(avatar: u.avatar, fallbackText: name, size: 42),
            title: name,
            subtitle: '互关好友',
            busy: busy,
            onTap: busy ? null : () => _sendDm(u),
          );
        },
      );
    }

    final keyword = _searchCtrl.text.trim().toLowerCase();
    final items = _groups
        .where((g) =>
            keyword.isEmpty ||
            g.groupName.toLowerCase().contains(keyword) ||
            g.groupId.toLowerCase().contains(keyword))
        .toList();
    if (items.isEmpty) {
      return const Center(
          child: Text('暂无群聊',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13)));
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (_, int i) {
        final g = items[i];
        final busy = _sendingKey == 'group:${g.groupId}';
        return _Tile(
          avatar: Container(
            width: 42,
            height: 42,
            decoration: const BoxDecoration(
              borderRadius: BorderRadius.all(Radius.circular(10)),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF123A6B), Color(0xFF0F6E56)],
              ),
            ),
            alignment: Alignment.center,
            child: Text(g.avatar.isEmpty ? '⛵' : g.avatar,
                style: const TextStyle(fontSize: 20)),
          ),
          title: g.groupName,
          subtitle: '${g.memberCount} 名船员',
          busy: busy,
          onTap: busy ? null : () => _sendGroup(g),
        );
      },
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.avatar,
    required this.title,
    required this.subtitle,
    required this.busy,
    required this.onTap,
  });

  final Widget avatar;
  final String title;
  final String subtitle;
  final bool busy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.cardBorder),
          ),
          child: Row(
            children: [
              avatar,
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(subtitle,
                        style: const TextStyle(
                            color: AppColors.textTertiary, fontSize: 11)),
                  ],
                ),
              ),
              if (busy)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: AppColors.gold),
                )
              else
                const Icon(Icons.send_outlined,
                    size: 18, color: AppColors.gold),
            ],
          ),
        ),
      ),
    );
  }
}
