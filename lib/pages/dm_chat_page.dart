import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart'; // Clipboard（v2.9.17 长按复制）
import 'package:shared_preferences/shared_preferences.dart';

import '../services/chat_link_util.dart';
import '../services/cloud_api.dart';
import '../services/cloud_models.dart';
import '../widgets/keyboard_dismiss.dart';
import '../widgets/post_share_msg_card.dart';
import '../widgets/alert_toast.dart';
import '../services/dm_notify_service.dart';
import '../services/social_state.dart';
import '../theme/colors.dart';
import '../pages/user_profile_page.dart';
import '../widgets/user_avatar.dart';

/// 私信会话页（v2.9.9）：消息气泡（我=右金色，对方=左深蓝）+ 底部输入条。
/// v2.9.13 bug1b：本地缓存秒开（per uid+peer 独立，防串号）+ 上滑分页加载更早历史
/// + 时间正序新消息在底部；页内 10s 轮询 + 发送后重拉（无 WebSocket）。
class DmChatPage extends StatefulWidget {
  const DmChatPage({super.key, required this.peerId, required this.peerNickname});

  final int peerId;
  final String peerNickname;

  @override
  State<DmChatPage> createState() => _DmChatPageState();
}

class _DmChatPageState extends State<DmChatPage> with WidgetsBindingObserver {
  static const int _pageSize = 50;

  final CloudApi _api = CloudApi.instance;
  final TextEditingController _ctrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  List<CloudDmMessage> _msgs = [];
  String? _peerAvatar;
  bool _peerClosed = false; // v2.9.11：对方账号已注销（头像点击无响应）
  bool _loading = true;
  bool _sending = false;
  bool _loadingMore = false; // 上滑拉更早历史进行中
  bool _hasMore = false; // 还有更早历史
  Timer? _poll;
  int? _uid; // 缓存 key 用（账号维度隔离）
  // v2.9.17 引用回复：待引用目标（发送成功清空；引用条在输入条上方）
  CloudDmMessage? _replyTarget;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // v2.9.13 bug1a：停留本会话页期间，全局通知服务抑制本会话的系统通知
    //（新消息由页内轮询直接上屏），离开时清除
    DmNotifyService.activePeerId = widget.peerId;
    _scrollCtrl.addListener(_onScroll);
    _initUidAndLoad();
    _loadPeerAvatar();
    _startPoll();
  }

  Future<void> _initUidAndLoad() async {
    try {
      _uid = await MeState.instance.uid();
    } catch (_) {
      _uid = null; // uid 拉取失败走无账号 key 兜底（缓存仍可用但不隔离）
    }
    await _loadCache();
    await _reload(silent: true);
  }

  // ── 本地缓存（杀进程重开秒开；账号维度 key 防串号）──
  String get _cacheKey => 'dm_cache_${_uid ?? 'x'}_peer${widget.peerId}';

  Future<void> _loadCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey);
      if (raw == null || !mounted) return;
      final arr = (jsonDecode(raw) as List<dynamic>)
          .map((e) => CloudDmMessage.fromJson(e as Map<String, dynamic>))
          .toList();
      if (!mounted) return;
      setState(() {
        if (_msgs.isEmpty) {
          _msgs = _merge(_msgs, arr);
          _loading = false;
        }
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => _jumpBottom());
    } catch (_) {
      // 缓存损坏静默忽略（云端为准）
    }
  }

  Future<void> _saveCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // 只留最新 200 条（更早的按需云端分页拉）
      final keep = _msgs.length > 200 ? _msgs.sublist(_msgs.length - 200) : _msgs;
      await prefs.setString(
          _cacheKey, jsonEncode(keep.map((m) => {
                'id': m.id, 'senderId': m.senderId, 'content': m.content,
                'createdAt': m.createdAt, 'mine': m.mine,
                // v2.9.17：缓存引用 id（digest 无需持久化——重启后内存回查重建）
                if (m.replyToMsgId != null) 'replyToMsgId': m.replyToMsgId,
              }).toList()));
    } catch (_) {
      // 写盘失败静默
    }
  }

  /// 按 id 去重合并 + 升序
  List<CloudDmMessage> _merge(List<CloudDmMessage> a, List<CloudDmMessage> b) {
    final map = <int, CloudDmMessage>{};
    for (final m in [...a, ...b]) {
      map[m.id] = m;
    }
    final list = map.values.toList()..sort((x, y) => x.id.compareTo(y.id));
    return list;
  }

  // ── 分页：滚到接近顶部时拉更早历史 ──
  void _onScroll() {
    if (!_hasMore || _loadingMore || _msgs.isEmpty) return;
    if (_scrollCtrl.position.pixels < 200) {
      _loadMore();
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _msgs.isEmpty) return;
    setState(() => _loadingMore = true);
    // 记录加载前滚动状态：预置更早消息后按差值回位，视觉不跳动
    final oldPixels = _scrollCtrl.hasClients ? _scrollCtrl.position.pixels : 0.0;
    final oldMax = _scrollCtrl.hasClients ? _scrollCtrl.position.maxScrollExtent : 0.0;
    try {
      final page = await _api.fetchDmMessages(widget.peerId, before: _msgs.first.id, limit: _pageSize);
      if (!mounted) return;
      setState(() {
        _msgs = _merge(_msgs, page.list);
        _hasMore = page.hasMore;
        _loadingMore = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollCtrl.hasClients) {
          final newMax = _scrollCtrl.position.maxScrollExtent;
          _scrollCtrl.jumpTo((newMax - oldMax + oldPixels).clamp(0.0, newMax));
        }
      });
    } on ApiException {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  // v2.9.12：轮询生命周期感知 —— App 退后台暂停定时器（省电/省请求量），
  // 回前台立即拉一次并恢复轮询
  void _startPoll() {
    _poll ??= Timer.periodic(const Duration(seconds: 10), (_) => _reload(silent: true));
  }

  void _stopPoll() {
    _poll?.cancel();
    _poll = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (mounted) _reload(silent: true);
      _startPoll();
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _stopPoll();
    }
  }

  // 对方头像（profile 接口游客可读；失败静默走首字兜底）
  Future<void> _loadPeerAvatar() async {
    try {
      final p = await _api.fetchUserProfile(widget.peerId);
      if (!mounted) return;
      setState(() {
        _peerAvatar = p.avatar;
        _peerClosed = p.closed;
      });
    } catch (_) {
      // 静默：保留首字兜底
    }
  }

  @override
  void dispose() {
    if (DmNotifyService.activePeerId == widget.peerId) {
      DmNotifyService.activePeerId = null;
    }
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _ctrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _jumpBottom() {
    if (_scrollCtrl.hasClients && _msgs.isNotEmpty) {
      _scrollCtrl.jumpTo(_scrollCtrl.position.maxScrollExtent);
    }
  }

  Future<void> _reload({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    // v2.9.18：仅在合并后有新消息时才滚到底——修复 10s 轮询无条件
    // _jumpBottom 把正在读历史的用户拽回底部的问题（空轮询不再跳）
    final int prevLastId = _msgs.isNotEmpty ? _msgs.last.id : 0;
    try {
      final page = await _api.fetchDmMessages(widget.peerId);
      if (!mounted) return;
      setState(() {
        // 云端最新 200 条为权威；与本地缓存（可能含更早分页）合并去重
        _msgs = _merge(_msgs, page.list);
        _hasMore = page.hasMore;
        _loading = false;
      });
      await _saveCache();
      // 新消息到达 → 滚到底（发送后 / 收到新消息 / 首次加载均覆盖；
      // 空轮询无新消息 → 保持当前阅读位置）
      final bool hasNew = _msgs.isNotEmpty && _msgs.last.id > prevLastId;
      if (hasNew) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _jumpBottom());
      }
    } on ApiException {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _send() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    _ctrl.clear();
    try {
      // v2.9.17：带引用目标发送（服务端校验属会话才落库，失效引用不阻断发送）
      await _api.sendDm(toUid: widget.peerId, content: text, replyToMsgId: _replyTarget?.id);
      if (mounted) setState(() => _replyTarget = null); // 发送成功清引用条
      await _reload(silent: true);
    } on ApiException catch (e) {
      if (mounted) {
        _ctrl.text = text; // 失败回填
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(e.message, style: const TextStyle(color: Colors.white, fontSize: 13)),
          backgroundColor: AppColors.coral,
          behavior: SnackBarBehavior.floating,
        ));
      }
    } catch (_) {
      if (mounted) _ctrl.text = text;
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  // ── v2.9.17 长按菜单（复制 + 引用回复）与引用摘要 ──────────────
  /// 引用摘要解析：优先服务端 digest；本地缓存消息（无 digest）按
  /// replyToMsgId 在内存列表回查重建（查不到 → 「原消息已被删除」降级）
  ReplyDigest? _resolveDmReply(CloudDmMessage m) {
    if (m.replyTo != null) return m.replyTo;
    final int? rid = m.replyToMsgId;
    if (rid == null) return null;
    final int idx = _msgs.indexWhere((x) => x.id == rid);
    if (idx < 0) return ReplyDigest(msgId: rid, missing: true);
    final CloudDmMessage orig = _msgs[idx];
    return ReplyDigest(
      msgId: rid,
      senderName: orig.mine ? '我' : widget.peerNickname,
      msgType: 'text',
      excerpt: orig.content,
    );
  }

  /// 长按菜单（v2.9.17：复制 + 引用回复；样式与群聊长按菜单一致）
  void _showMsgActions(CloudDmMessage m) {
    // 空白文本隐藏复制（边界：content 为空/纯空白时不给复制入口）
    final bool canCopy = m.content.trim().isNotEmpty;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF101B2B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
      ),
      builder: (BuildContext sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (canCopy)
              ListTile(
                leading: const Icon(Icons.copy_all_outlined, color: AppColors.gold),
                title: const Text('复制',
                    style: TextStyle(color: AppColors.textPrimary, fontSize: 14)),
                onTap: () async {
                  Navigator.pop(sheetCtx);
                  await Clipboard.setData(ClipboardData(text: m.content));
                  if (!mounted) return;
                  showSuccessToast(context, '已复制');
                },
              ),
            ListTile(
              leading: const Icon(Icons.reply, color: AppColors.gold),
              title: const Text('引用回复',
                  style: TextStyle(color: AppColors.textPrimary, fontSize: 14)),
              onTap: () {
                Navigator.pop(sheetCtx);
                setState(() => _replyTarget = m);
              },
            ),
          ],
        ),
      ),
    );
  }

  /// 输入条上方引用条：昵称 + 摘要（私信仅文本，无缩略图分支）
  Widget _buildQuoteBar() {
    final CloudDmMessage t = _replyTarget!;
    final ReplyDigest d = _resolveDmReply(t) ?? ReplyDigest(msgId: t.id);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
      decoration: const BoxDecoration(
        color: Color(0x59000000),
        border: Border(left: BorderSide(color: AppColors.gold, width: 3)),
        borderRadius: BorderRadius.horizontal(left: Radius.circular(4)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('引用 ${t.mine ? '我' : widget.peerNickname}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 11, color: AppColors.gold)),
                Text(
                  d.missing ? '原消息已被删除' : d.excerpt,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 12, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          GestureDetector(
            onTap: () => setState(() => _replyTarget = null),
            behavior: HitTestBehavior.opaque,
            child: const Padding(
              padding: EdgeInsets.all(4),
              child: Icon(Icons.close, size: 16, color: AppColors.textHint),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.abyss,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppColors.parchment),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(widget.peerNickname,
            style: const TextStyle(color: AppColors.textPrimary, fontSize: 17, fontWeight: FontWeight.w700)),
        centerTitle: true,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.gold))
          : Column(
              children: [
                Expanded(
                  child: _msgs.isEmpty
                      ? const Center(
                          child: Text('暂无消息，等待船员互动',
                              style: TextStyle(color: AppColors.textTertiary, fontSize: 13)))
                      : ListView.builder(
                          controller: _scrollCtrl,
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                          // 头部 = 更早历史加载态（上滑自动触发，滚到顶部附近拉 before 分页）
                          itemCount: _msgs.length + (_hasMore || _loadingMore ? 1 : 0),
                          itemBuilder: (context, i) {
                            final showHeader = _hasMore || _loadingMore;
                            if (showHeader && i == 0) {
                              return Padding(
                                padding: const EdgeInsets.symmetric(vertical: 10),
                                child: Center(
                                  child: _loadingMore
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                              strokeWidth: 2, color: AppColors.gold))
                                      : const Text('上滑加载更早消息',
                                          style: TextStyle(
                                              color: AppColors.textHint, fontSize: 12)),
                                ),
                              );
                            }
                            // 有 header 时 i-1 对齐消息数组；无 header 时 i 直接对齐
                            return _buildBubble(_msgs[showHeader ? i - 1 : i]);
                          },
                        ),
                ),
                // 输入条（v2.9.17：上方引用条与群聊一致）
                SafeArea(
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                    decoration: BoxDecoration(
                      color: const Color(0xB30A1F3D),
                      border: Border.all(color: AppColors.cardBorder),
                      boxShadow: AppColors.cardShadow,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_replyTarget != null) _buildQuoteBar(),
                        Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _ctrl,
                            onTapOutside: unfocusOnTapOutside, // 点空白收起键盘（v2.9.13）
                            maxLines: null,
                            style: const TextStyle(color: AppColors.textPrimary, fontSize: 14),
                            decoration: InputDecoration(
                              hintText: '发消息…',
                              hintStyle: const TextStyle(color: AppColors.textHint, fontSize: 13),
                              isDense: true,
                              contentPadding:
                                  const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              filled: true,
                              fillColor: const Color(0x59000000), // H5 输入框 rgba(0,0,0,.35)
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(20),
                                borderSide: const BorderSide(color: Color(0x1A7DC4FF)),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(20),
                                borderSide: const BorderSide(color: Color(0x1A7DC4FF)),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: _sending ? null : _send,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.gold,
                            foregroundColor: const Color(0xFF0A1F3D),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                          ),
                          child: const Text('发送', style: TextStyle(fontSize: 13)),
                        ),
                      ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  // v2.9.13：消息时间统一 yyyy-MM-dd HH:mm（24 小时制，自己/对方气泡一致，
  // 不分当天跨天）。服务端 createdAt 为 Unix 毫秒（UTC 绝对时间），
  // DateTime.fromMillisecondsSinceEpoch 即 toLocal 语义（转设备本地时区后格式化，
  // 不硬编码时区）。
  String _fmtMsgTime(DateTime t) {
    final hh = t.hour.toString().padLeft(2, '0');
    final mm = t.minute.toString().padLeft(2, '0');
    final mo = t.month.toString().padLeft(2, '0');
    final d = t.day.toString().padLeft(2, '0');
    return '${t.year}-$mo-$d $hh:$mm';
  }

  /// 气泡内引用块（v2.9.17：私信仅文本，样式对齐群聊 _quoteBlock 文本分支；
  /// missing 降级「原消息已被删除」；私信无撤回/图片形态）
  Widget _buildBubbleQuoteBlock(CloudDmMessage m) {
    final ReplyDigest r = _resolveDmReply(m) ?? ReplyDigest(msgId: m.replyToMsgId ?? 0);
    final String text = r.missing
        ? '原消息已被删除'
        : '${r.senderName}:${r.excerpt}';
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0x1A000000),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        // 与群聊 _quoteBlock 同色（深色 70% 黑，金/米气泡底均清晰）
        style: const TextStyle(fontSize: 12, color: Color(0xB3000000)),
      ),
    );
  }

  Widget _buildBubble(CloudDmMessage m) {
    final isMine = m.mine;
    final time = DateTime.fromMillisecondsSinceEpoch(m.createdAt);
    final timeLabel = _fmtMsgTime(time);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        mainAxisAlignment: isMine ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isMine)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: GestureDetector(
                // 点击对方头像 → 对方船长主页（与 @跳转规则一致：游客可读直跳）
                onTap: () {
                  // v2.9.11 账号注销：对方已注销时点击无响应
                  if (_peerClosed) return;
                  Navigator.of(context).push(
                    MaterialPageRoute(
                        builder: (_) => UserProfilePage(uid: widget.peerId)),
                  );
                },
                child: UserAvatar(
                    avatar: _peerAvatar,
                    fallbackText: widget.peerNickname,
                    size: 28,
                    fontSize: 12),
              ),
            ),
          Flexible(
            child: Column(
              crossAxisAlignment: isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                // v2.9.17：长按菜单（复制/引用回复）
                GestureDetector(
                  onLongPress: () => _showMsgActions(m),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    constraints: const BoxConstraints(maxWidth: 260),
                    decoration: BoxDecoration(
                      // 气泡既定规范：左（对方）浅米色 / 右（己方）金色
                      gradient: isMine ? AppColors.btnGoldGradient : null,
                      color: isMine ? null : AppColors.parchment,
                      borderRadius: BorderRadius.only(
                        topLeft: const Radius.circular(12),
                        topRight: const Radius.circular(12),
                        bottomLeft: Radius.circular(isMine ? 12 : 2),
                        bottomRight: Radius.circular(isMine ? 2 : 12),
                      ),
                      border: Border.all(color: const Color(0x1AFFFFFF)),
                      boxShadow: AppColors.cardShadow,
                    ),
                    // v2.9.17：引用块嵌在气泡顶部（私信仅文本，样式对齐群聊）
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                      children: [
                        if (m.replyToMsgId != null) _buildBubbleQuoteBlock(m),
                        if (PostShareMsgCard.isPostShareText(m.content))
                          // v3.x 帖子分享卡片：点击 → App 内打开帖子详情
                          PostShareMsgCard(
                            content: m.content,
                            textColor: isMine ? AppColors.goldBtnText : AppColors.ink,
                          )
                        else if (kUrlPattern.hasMatch(m.content))
                          // v3.x 对齐群聊：文本含链接 → 蓝色可点（帖子链接站内打开）
                          LinkifiedText(
                            text: m.content,
                            baseStyle: TextStyle(
                                color: isMine ? AppColors.goldBtnText : AppColors.ink,
                                fontSize: 14, height: 1.4),
                            onLinkTap: openExternalLink,
                          )
                        else
                          Text(m.content,
                              style: TextStyle(
                                  color: isMine ? AppColors.goldBtnText : AppColors.ink,
                                  fontSize: 14, height: 1.4)),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(timeLabel,
                      style: const TextStyle(color: AppColors.textTertiary, fontSize: 10)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
