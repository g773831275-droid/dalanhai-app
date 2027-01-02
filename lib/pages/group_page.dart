import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart'; // Clipboard（v2.9.17 长按复制）
import 'package:image_picker/image_picker.dart';

import '../services/cloud_api.dart';
import '../services/cloud_models.dart';
import '../services/chat_image_service.dart';
import '../services/chat_link_util.dart';
import '../services/sticker_manifest.dart';
import '../widgets/net_image.dart';
import '../widgets/post_share_msg_card.dart';
import '../services/media_sign_cache.dart';
import '../services/image_save_service.dart';
import '../data/group_message_db.dart';
import '../widgets/keyboard_dismiss.dart';
import '../services/social_state.dart';
import '../pages/user_profile_page.dart';
import '../theme/colors.dart';
import '../widgets/alert_toast.dart';
import '../widgets/user_avatar.dart';

/// 群聊页 — 对应 H5 renderGroup（v2.9.10 后端接入第一版）
/// 数据源：GET /api/group/:groupId/info + /msg（分页历史）+ POST /msg（发送，风控审核）
/// 已读：进群/收到新消息自动 markGroupRead；未读角标由闹市列表动态刷新
/// 交互：乐观发送（本地即时渲染气泡，回执成功才算发送完成，失败 toast 回填）；
/// 上拉加载更早历史消息；空输入发送置灰；气泡/输入框布局沿用现有 UI
///
/// v2.9.14 顺序修复：轮询/首拉合并统一按 msg_id 升序重排——服务端最新-20
/// 窗口在消息被删/本地库空洞/换设备时下滑，会把本地缺失的旧消息当 fresh
/// 卷进来，直接尾部追加会破坏 msg_id 单调性（旧消息跑到列表最底部）。

/// 消息按 msg_id 升序（等同服务端时间序）。
/// 乐观发送中的临时气泡 msgId 为负数（-timestamp），用哨兵值恒排最后，
/// 避免 sort 把「发送中」的气泡拽到列表顶端。
int _msgIdOrder(CloudGroupMessage a, CloudGroupMessage b) {
  const int sentinel = 0x7FFFFFFFFFFFFFFF;
  final int av = a.msgId <= 0 ? sentinel : a.msgId;
  final int bv = b.msgId <= 0 ? sentinel : b.msgId;
  return av.compareTo(bv);
}
class GroupPage extends StatefulWidget {
  final String groupId; // 云端固定群 id（g001-g006）
  const GroupPage({super.key, required this.groupId});

  @override
  State<GroupPage> createState() => _GroupPageState();
}

class _GroupPageState extends State<GroupPage> with WidgetsBindingObserver {
  final CloudApi _api = CloudApi.instance;
  final _inputCtrl = TextEditingController();
  // v2.9.16 输入栏改版：多行输入 + 表情面板切换（面板为阶段 6 占位）
  final _inputFocus = FocusNode();
  bool _showEmojiPanel = false;
  // v2.9.16 阶段2 引用回复：引用条目标 / 气泡定位 key / 高亮闪烁 id
  CloudGroupMessage? _replyTarget;
  final Map<int, GlobalKey> _bubbleKeys = <int, GlobalKey>{};
  int? _hlMsgId;
  // v2.9.16 阶段4 仅自己可见删除：本地隐藏 msg_id 集合（轮询合并过滤，防复活）
  Set<int> _hiddenIds = <int>{};
  // v2.9.16 阶段6 表情选择器当前分组 tab
  int _stickerTab = 0;
  final _scrollCtrl = ScrollController();
  final List<CloudGroupMessage> _msgs = [];
  CloudGroupInfo? _info;
  int _myUid = 0;
  bool _loading = true;
  bool _loadingOlder = false;
  bool _reachedEnd = false;
  bool _sending = false;
  bool _canSend = false;
  bool _pickingImage = false;
  int _pollSeq = 0;
  Timer? _poll;
  // v3.x gap 修复：增量拉新单次轮询最大续拉轮数（50/批 × 20 轮 = 单次最多补 1000 条，
  // 防极端堆积时轮询失控；超出部分下轮轮询继续追）
  static const int _gapSyncMaxRounds = 20;
  // v2.9.16 图片消息：tempId(负数) → 已压缩待发图（重试用）；失败态不落库（重进即失）
  final Map<int, ChatImagePrepared> _pendingImg = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _init();
    _scrollCtrl.addListener(_onScroll);
    _startPoll();
  }

  // v2.9.12：轮询生命周期感知 —— App 退后台暂停定时器，回前台恢复
  void _startPoll() {
    _poll ??= Timer.periodic(const Duration(seconds: 10), (_) => _pollNew());
  }

  void _stopPoll() {
    _poll?.cancel();
    _poll = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (mounted) _pollNew();
      _startPoll();
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _stopPoll();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _inputCtrl.dispose();
    _inputFocus.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  /// 表情面板 ↔ 软键盘互斥切换：开面板收键盘，关面板弹回键盘
  void _toggleEmojiPanel() {
    if (_showEmojiPanel) {
      setState(() => _showEmojiPanel = false);
      _inputFocus.requestFocus();
    } else {
      _inputFocus.unfocus();
      setState(() => _showEmojiPanel = true);
    }
  }

  // ── v2.9.16 阶段2 引用回复 ─────────────────────────────────────────
  /// 引用摘要解析：优先服务端 digest；本地缓存消息（无 digest）按
  /// replyToMsgId 在内存列表回查重建（含 revoked/image 降级，查不到 → 已被删除）
  ReplyDigest? _resolveReply(CloudGroupMessage m) {
    if (m.replyTo != null) return m.replyTo;
    final int? rid = m.replyToMsgId;
    if (rid == null) return null;
    final int idx = _msgs.indexWhere((x) => x.msgId == rid);
    if (idx < 0) return ReplyDigest(msgId: rid, missing: true);
    final CloudGroupMessage orig = _msgs[idx];
    if (orig.revokedAt != null) {
      return ReplyDigest(msgId: rid, revoked: true, senderName: orig.senderName);
    }
    if (orig.msgType == 'image') {
      final GroupImagePayload? p = orig.imagePayload;
      return ReplyDigest(
        msgId: rid,
        senderName: orig.senderName,
        msgType: 'image',
        thumbKey: p?.thumbKey,
        w: p?.w ?? 0,
        h: p?.h ?? 0,
      );
    }
    // v3.x sticker 引用摘要：表情→【文案】兜底【表情包】，不输出原始 JSON
    if (orig.msgType == 'sticker') {
      return ReplyDigest(
        msgId: rid,
        senderName: orig.senderName,
        msgType: 'text',
        excerpt: friendlyGroupPreview(orig.content),
      );
    }
    return ReplyDigest(
      msgId: rid,
      senderName: orig.senderName,
      msgType: 'text',
      excerpt: orig.content,
    );
  }

  /// 长按菜单（阶段2 引用回复；阶段3 撤回；阶段4 删除后续接入）
  void _showMsgActions(CloudGroupMessage m) {
    if (m.msgId < 0 || m.revokedAt != null) return; // 临时/已撤回无入口
    // 阶段3 撤回入口：仅本人 + 未撤回 + 2 分钟内（服务端二次校验）
    final bool canRevoke = m.senderUid == _myUid &&
        DateTime.now().millisecondsSinceEpoch - m.createdAt <= 2 * 60 * 1000;
    // v2.9.17 复制入口：仅文本消息（图片/表情/墓碑不显示）；空白文本隐藏
    final bool canCopy =
        m.msgType == 'text' && m.content.trim().isNotEmpty;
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
                _inputFocus.requestFocus();
              },
            ),
            if (canRevoke)
              ListTile(
                leading: const Icon(Icons.undo, color: AppColors.textSecondary),
                title: const Text('撤回',
                    style: TextStyle(
                        color: AppColors.textPrimary, fontSize: 14)),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _revokeMessage(m);
                },
              ),
            // 阶段4 仅自己可见删除：所有非临时消息均可删（含他人/墓碑）
            ListTile(
              leading: const Icon(Icons.delete_outline,
                  color: AppColors.textSecondary),
              title: const Text('删除（仅自己可见）',
                  style: TextStyle(
                      color: AppColors.textPrimary, fontSize: 14)),
              onTap: () {
                Navigator.pop(sheetCtx);
                _hideMessage(m);
              },
            ),
          ],
        ),
      ),
    );
  }

  /// 阶段3 撤回：置服务端 revoked_at → 回执墓碑替换内存并落库
  /// （本地库 revoked_at 参与合并，重进/轮询不复活原文）
  Future<void> _revokeMessage(CloudGroupMessage m) async {
    try {
      final revoked = await _api.revokeGroupMessage(widget.groupId, m.msgId);
      final int idx = _msgs.indexWhere((x) => x.msgId == m.msgId);
      if (idx >= 0) setState(() => _msgs[idx] = revoked);
      if (_myUid > 0) {
        try {
          await GroupMessageDb.instance.upsertOne(_myUid, revoked);
        } catch (_) {}
      }
    } on ApiException catch (e) {
      if (mounted) showAlertToast(context, e.message); // 超时/已撤回等
    } catch (_) {
      if (mounted) showAlertToast(context, '撤回失败，请稍后重试');
    }
  }

  /// 阶段4 仅自己可见删除：仅本地内存 + sqflite 隐藏表；服务端不动、他人端不变。
  /// 隐藏表持久化屏蔽 → 轮询/回执 upsert 回来也会被清，重进不复活。
  Future<void> _hideMessage(CloudGroupMessage m) async {
    setState(() {
      _msgs.removeWhere((x) => x.msgId == m.msgId);
      _hiddenIds.add(m.msgId); // 内存集合同步，轮询合并立即过滤
    });
    if (_myUid > 0) {
      try {
        await GroupMessageDb.instance
            .hideMessage(_myUid, m.msgId, widget.groupId);
      } catch (_) {}
    }
  }

  /// 阶段6 表情选择器：顶部分组 tab（日常/航海/emoji）+ 网格平铺；
  /// sticker tap 即发送（单气泡一张表情不混文字）；
  /// emoji tap = 光标处插入输入框（微信式连续点选+文字混排，点发送才一次性发出）
  Widget _buildStickerPanel() {
    return Container(
      height: 240,
      decoration: const BoxDecoration(
        color: AppColors.abyss,
        border: Border(top: BorderSide(color: AppColors.cardBorder)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              for (int i = 0; i < kStickerPacks.length + 1; i++)
                GestureDetector(
                  onTap: () => setState(() => _stickerTab = i),
                  behavior: HitTestBehavior.opaque,
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Text(
                      i < kStickerPacks.length
                          ? kStickerPacks[i].title
                          : '😀 Emoji',
                      style: TextStyle(
                        fontSize: 13,
                        color: _stickerTab == i
                            ? AppColors.gold
                            : AppColors.textHint,
                        fontWeight: _stickerTab == i
                            ? FontWeight.w700
                            : FontWeight.w400,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          Expanded(
            child: _stickerTab < kStickerPacks.length
                ? GridView.count(
                    crossAxisCount: 5,
                    childAspectRatio: 1.2,
                    padding: const EdgeInsets.all(8),
                    children: kStickerPacks[_stickerTab]
                        .items
                        .map((StickerItem it) => GestureDetector(
                              onTap: () => _sendSticker(kStickerPacks[_stickerTab], it),
                              behavior: HitTestBehavior.opaque,
                              child: Center(
                                  child: Image.asset(it.assetPath,
                                      width: 44, height: 44)),
                            ))
                        .toList(),
                  )
                : GridView.count(
                    crossAxisCount: 8,
                    padding: const EdgeInsets.all(8),
                    children: kEmojiPageChars
                        .map((String ch) => GestureDetector(
                              onTap: () => _insertEmojiAtCursor(ch),
                              behavior: HitTestBehavior.opaque,
                              child: Center(
                                  child: Text(ch,
                                      style: const TextStyle(fontSize: 24))),
                            ))
                        .toList(),
                  ),
          ),
        ],
      ),
    );
  }

  /// 阶段6 发送表情消息（乐观渲染回执替换，与文字同模式）
  Future<void> _sendSticker(StickerPack pack, StickerItem item) async {
    final tempId = -DateTime.now().millisecondsSinceEpoch;
    final temp = CloudGroupMessage(
      msgId: tempId,
      groupId: widget.groupId,
      senderUid: _myUid,
      senderName: '我',
      content: jsonEncode(
          {'packageId': pack.packageId, 'stickerId': item.stickerId}),
      createdAt: DateTime.now().millisecondsSinceEpoch,
      msgType: 'sticker',
    );
    setState(() => _msgs.add(temp));
    _scrollToBottom();
    try {
      final sent = await _api
          .sendGroupSticker(widget.groupId, pack.packageId, item.stickerId);
      if (!mounted) return;
      final int idx = _msgs.indexWhere((m) => m.msgId == tempId);
      if (idx >= 0) setState(() => _msgs[idx] = sent);
      if (_myUid > 0) {
        try {
          await GroupMessageDb.instance.upsertOne(_myUid, sent);
        } catch (_) {}
      }
      _markRead();
    } catch (_) {
      if (!mounted) return;
      setState(() => _msgs.removeWhere((m) => m.msgId == tempId));
      showAlertToast(context, '表情发送失败，请稍后重试');
    }
  }

  /// 微信式 emoji 插入：只写入「说点什么…」输入框光标处，面板保持打开、
  /// 不发送不新增消息；只有点「发送」按钮才把完整内容作为一条文本消息发出。
  /// - 有效选区（长按选中）→ 替换选中段；无选区 → 插到光标处/末尾
  /// - 光标（selection offset 均为 UTF-16 code unit）移到插入内容之后
  /// - 程序化写 value 不触发 onChanged，_canSend 需手动同步
  void _insertEmojiAtCursor(String emoji) {
    final String text = _inputCtrl.text;
    final TextSelection sel = _inputCtrl.selection;
    String next;
    int caret;
    if (sel.isValid && sel.baseOffset >= 0 && sel.extentOffset >= 0) {
      final int start = sel.start <= sel.end ? sel.start : sel.end;
      final int end = sel.start <= sel.end ? sel.end : sel.start;
      next = text.replaceRange(start, end, emoji);
      caret = start + emoji.length;
    } else {
      // 无有效选区（未聚焦/被清除）：插到末尾（微信同款兜底）
      next = text + emoji;
      caret = next.length;
    }
    _inputCtrl.value =
        TextEditingValue(text: next, selection: TextSelection.collapsed(offset: caret));
    final bool can = next.trim().isNotEmpty;
    if (can != _canSend) setState(() => _canSend = can);
  }

  /// 输入框上方引用条：昵称 + 摘要（图片用 thumbKey 小缩略图 + [图片]，不拉原图）
  Widget _buildQuoteBar() {
    final CloudGroupMessage t = _replyTarget!;
    final ReplyDigest d = _resolveReply(t) ?? ReplyDigest(msgId: t.msgId);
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
            child: Row(
              children: [
                if (d.msgType == 'image')
                  FutureBuilder<String?>(
                    future: d.thumbKey == null
                        ? Future<String?>.value(null)
                        : MediaSignCache.instance.urlForKey(d.thumbKey!),
                    builder: (context, snap) {
                      final url = snap.data;
                      return Container(
                        width: 26,
                        height: 26,
                        margin: const EdgeInsets.only(right: 6),
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: AppColors.card,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        alignment: Alignment.center,
                        child: (url == null || url.isEmpty)
                            ? const Text('图',
                                style: TextStyle(
                                    fontSize: 10, color: AppColors.textHint))
                            : ChatNetworkImage(
                                url: url,
                                width: 26,
                                height: 26,
                                fit: BoxFit.cover,
                                errorWidget: const Text('图',
                                    style: TextStyle(
                                        fontSize: 10,
                                        color: AppColors.textHint)),
                              ),
                      );
                    },
                  ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('引用 ${t.senderName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 11, color: AppColors.gold)),
                      Text(
                        d.msgType == 'image' ? '[图片]' : d.excerpt,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.textSecondary),
                      ),
                    ],
                  ),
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

  /// 点引用块：滚动定位原消息 + 高亮闪烁（两次短闪）
  void _scrollToQuoted(int msgId) {
    final BuildContext? ctx = _bubbleKeys[msgId]?.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(ctx,
          duration: const Duration(milliseconds: 300), alignment: 0.3);
    }
    void set(bool v) {
      if (!mounted) return;
      setState(() => _hlMsgId = v ? msgId : null);
    }

    set(true);
    Future<void>.delayed(const Duration(milliseconds: 350), () => set(false));
    Future<void>.delayed(const Duration(milliseconds: 700), () => set(true));
    Future<void>.delayed(const Duration(milliseconds: 1050), () => set(false));
  }

  Future<void> _init() async {
    try {
      _myUid = await MeState.instance.uid();
    } on ApiException {
      _myUid = 0;
    }
    // v2.9.14 本地先渲染：SQLite 秒读，不再全屏转圈等网络。
    // 本地无数据（首次进群/新用户）→ 轻量空态文案，后台静默拉取。
    List<CloudGroupMessage> local = const [];
    if (_myUid > 0) {
      try {
        local = await GroupMessageDb.instance.loadLatest(_myUid, widget.groupId);
        // 阶段4：加载本地隐藏集合（杀 App 重进后轮询合并仍需过滤，防复活）
        _hiddenIds =
            await GroupMessageDb.instance.hiddenIds(_myUid, widget.groupId);
      } catch (_) {
        // 本地库异常不阻塞渲染，走网络兜底
      }
    }
    if (!mounted) return;
    setState(() {
      _msgs
        ..clear()
        ..addAll(local);
      // _loading 语义 = 后台首拉未完成（本地空且还没拉到网络数据时给轻量提示）
      _reachedEnd = local.length < 20;
    });
    if (local.isNotEmpty) {
      _scrollToBottom();
      _markRead(); // 进群即已读（以本地水位标记）
    }
    _loadInfo(); // 群名/成员数后台异步，拿到后局部更新标题区，不阻塞消息列表
    _pollNew(); // 后台静默补最新 20 条（含落库 + 内存合并）
  }

  /// 群元信息后台异步加载（失败静默，标题区留空不报错）
  Future<void> _loadInfo() async {
    try {
      final info = await _api.fetchGroupInfo(widget.groupId);
      if (!mounted) return;
      setState(() => _info = info);
    } on ApiException {
      // 静默
    }
  }

  /// 进群/收到新消息 → 标记已读（未读角标由闹市返回时刷新）
  Future<void> _markRead() async {
    if (_msgs.isEmpty) return;
    try {
      await _api.markGroupRead(widget.groupId, _msgs.last.msgId);
    } on ApiException {
      // 已读失败静默
    }
  }

  void _onScroll() {
    if (_scrollCtrl.hasClients &&
        _scrollCtrl.position.pixels < 60 &&
        !_loadingOlder &&
        !_reachedEnd &&
        _msgs.isNotEmpty) {
      _loadOlder();
    }
  }

  /// 上拉（滚动到顶）加载更早历史消息；保持视口位置不跳
  Future<void> _loadOlder() async {
    setState(() => _loadingOlder = true);
    final before = _msgs.first.msgId;
    // v2.9.18：插入前记录视口基准（修复历史加载后跳底 bug——
    // 旧公式 jumpTo(maxExtent - pixels + 80) 在顶部触发时 ≈ 跳到新列表底部）
    final double oldPixels =
        _scrollCtrl.hasClients ? _scrollCtrl.position.pixels : 0.0;
    final double oldMax =
        _scrollCtrl.hasClients ? _scrollCtrl.position.maxScrollExtent : 0.0;
    try {
      final older = await _api.fetchGroupMessages(widget.groupId, lastMsgId: before);
      if (!mounted) return;
      // 落库：更早历史同样 upsert（本地已有按 msg_id 覆盖不重复）
      if (_myUid > 0 && older.isNotEmpty) {
        try {
          await GroupMessageDb.instance.upsertAll(_myUid, older);
        } catch (_) {}
      }
      setState(() {
        _msgs
          ..insertAll(0, older)
          // 保险重排：prepend 语义由服务端 before 查询保证，此处防边界
          // （成本低，列表量级 ≤ 数百条）
          ..sort(_msgIdOrder);
        _reachedEnd = older.length < 20;
      });
      // 保持当前阅读位置：列表在头部插入 → 总高度增量 = newMax - oldMax，
      // 视口补偿到 oldPixels + 增量（与私信 _loadMore 同一公式）
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollCtrl.hasClients) {
          final double newMax = _scrollCtrl.position.maxScrollExtent;
          _scrollCtrl.jumpTo((newMax - oldMax + oldPixels).clamp(0.0, newMax));
        }
      });
    } on ApiException {
      // 静默（可再次触发）
    } finally {
      if (mounted) setState(() => _loadingOlder = false);
    }
  }

  /// 轮询拉新（v3.x gap 修复：按 msg_id 增量，替代原「恒拉最新 20 条」）
  ///
  /// - 游标真源 = 本地库 MAX(msg_id)（杀后台重进天然恢复，断线堆积 >limit 也按游标补齐）
  /// - 无本地数据（首次进群/缓存清空）→ 不带游标拉最新 20 条初始化（沿用 _reachedEnd 矫正）
  /// - 有水位 → 带 since_msg_id 增量拉（50/批），满页循环续拉直至追平（轮数上限保护）
  /// - 请求失败静默且不更新游标；无新消息不处理；上拉历史/去重逻辑零改动
  Future<void> _pollNew() async {
    _pollSeq++;
    final seq = _pollSeq;
    bool gotFresh = false;
    try {
      final watermark = _myUid > 0
          ? await GroupMessageDb.instance.maxMsgId(_myUid, widget.groupId)
          : null;
      if (!mounted || seq != _pollSeq) return;

      if (watermark == null) {
        // 初始化分支：建基线（原逻辑：满页矫正 _reachedEnd——新装首启本地空时
        // _loadInitial 种 true，首拉满页即证明群里不止一页，解除上拉拦截）
        final latest = await _api.fetchGroupMessages(widget.groupId);
        if (!mounted || seq != _pollSeq) return;
        if (mounted) setState(() => _loading = false);
        if (latest.length >= 20 && _reachedEnd) _reachedEnd = false;
        gotFresh = await _mergePollBatch(latest);
      } else {
        // 增量分支：since 游标循环续拉，补断线/后台期间堆积的消息断层
        var since = watermark;
        var rounds = 0;
        while (rounds < _gapSyncMaxRounds) {
          final batch = await _api.fetchGroupMessages(widget.groupId,
              sinceMsgId: since, limit: 50);
          if (!mounted || seq != _pollSeq) return;
          if (mounted) setState(() => _loading = false);
          final got = await _mergePollBatch(batch);
          gotFresh = gotFresh || got;
          if (batch.length < 50) break; // 不满页 = 已追平服务端
          final newMax = batch.last.msgId; // 服务端正序返回，末条即批内最大
          if (newMax <= since) break; // 防御：无推进即止
          since = newMax;
          rounds++;
        }
      }
      if (gotFresh) _markRead(); // 有新消息才标记已读（循环多批合并为一次）
      // v2.9.22 事件流：撤回/删除等变更触达「已缓存旧消息」的设备（最终一致）。
      // since_msg_id 增量拉新永远不会重发旧消息 → 撤回必须走独立事件通道。
      if (_myUid > 0 && mounted && seq == _pollSeq) {
        try {
          await _syncEvents(seq);
        } catch (_) {
          // 事件通道故障静默：不影响消息主链路，下轮轮询重试
        }
      }
    } on ApiException {
      // 静默：断网/超时保留本地数据与游标不更新，不报错、不清空、不转圈
      if (mounted) setState(() => _loading = false);
    }
  }

  /// v2.9.22 群事件流消费（对标大厂 seq 对账）：按 last_event_id 游标增量拉取
  /// revoke/delete 事件 → 本地置墓碑/删行 + 内存列表同步，撤回对所有设备最终一致。
  /// 游标 null（首次接入/老版本升级）→ 从 0 起步消费全量事件：升级设备借此
  /// 学到上线前发生的历史撤回；新装设备无缓存，消费历史事件无副作用。
  Future<void> _syncEvents(int seq) async {
    int? cursor =
        await GroupMessageDb.instance.eventCursor(_myUid, widget.groupId);
    bool changed = false;
    // 批循环：200/批直至追平（轮数上限保护；事件量级小，通常一轮结束）
    for (var round = 0; round < 20; round++) {
      final page = await _api
          .fetchGroupEvents(widget.groupId, sinceEventId: cursor ?? 0);
      if (!mounted || seq != _pollSeq) return;
      if (page.events.isEmpty) {
        if (cursor == null || cursor < page.latestEventId) {
          await GroupMessageDb.instance
              .setEventCursor(_myUid, widget.groupId, page.latestEventId);
        }
        break;
      }
      for (final e in page.events) {
        if (e.type == 'revoke') {
          await GroupMessageDb.instance.markRevoked(_myUid, e.msgId, e.createdAt);
          final idx = _msgs.indexWhere((m) => m.msgId == e.msgId);
          if (idx >= 0 && _msgs[idx].revokedAt == null) {
            final m = _msgs[idx];
            _msgs[idx] = CloudGroupMessage(
              msgId: m.msgId,
              groupId: m.groupId,
              senderUid: m.senderUid,
              senderName: m.senderName,
              senderAvatar: m.senderAvatar,
              senderClosed: m.senderClosed,
              content: '',
              createdAt: m.createdAt,
              msgType: m.msgType,
              replyToMsgId: m.replyToMsgId,
              replyTo: m.replyTo,
              revokedAt: e.createdAt,
            );
            changed = true;
          }
        } else if (e.type == 'delete') {
          await GroupMessageDb.instance.deleteLocalMessage(_myUid, e.msgId);
          final idx = _msgs.indexWhere((m) => m.msgId == e.msgId);
          if (idx >= 0) {
            _msgs.removeAt(idx);
            changed = true;
          }
        }
      }
      cursor = page.latestEventId;
      await GroupMessageDb.instance
          .setEventCursor(_myUid, widget.groupId, page.latestEventId);
      if (page.events.length < 200) break;
    }
    if (changed && mounted) setState(() {});
  }

  /// 轮询批次合并：落库 → 去重（known set + 隐藏表防复活）→ 按 msg_id 重排追加。
  /// 返回是否有真正新增（供调用方决定是否 markRead）。
  Future<bool> _mergePollBatch(List<CloudGroupMessage> batch) async {
    if (batch.isEmpty) return false;
    if (_myUid > 0) {
      try {
        // INSERT OR REPLACE，本地已有按 msg_id 覆盖不产生重复；水位随批维护
        await GroupMessageDb.instance.upsertAll(_myUid, batch);
      } catch (_) {
        // 库异常不阻塞内存渲染
      }
    }
    final known = _msgs.map((m) => m.msgId).toSet();
    final fresh = batch
        .where((m) =>
            m.msgId > 0 &&
            !known.contains(m.msgId) &&
            !_hiddenIds.contains(m.msgId)) // 阶段4：隐藏项不合并，防复活
        .toList();
    if (fresh.isEmpty) return false;
    // v2.9.14：合并后整体按 msg_id 重排——窗口下滑卷进来的旧消息归位，不尾部堆叠
    setState(() {
      _msgs
        ..addAll(fresh)
        ..sort(_msgIdOrder);
    });
    _scrollToBottom();
    return true;
  }

  /// 乐观发送：本地即时渲染 → 回执成功替换临时条目并标记已读；失败 toast 回填
  Future<void> _send() async {
    final text = _inputCtrl.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    _inputCtrl.clear();
    final tempId = -DateTime.now().millisecondsSinceEpoch;
    final temp = CloudGroupMessage(
      msgId: tempId,
      groupId: widget.groupId,
      senderUid: _myUid,
      senderName: '我',
      content: text,
      createdAt: DateTime.now().millisecondsSinceEpoch,
      replyToMsgId: _replyTarget?.msgId, // 引用：临时气泡经 resolver 回查渲染
    );
    setState(() => _msgs.add(temp));
    _scrollToBottom();
    try {
      final sent = await _api.sendGroupMessage(widget.groupId, text,
          replyToMsgId: _replyTarget?.msgId);
      if (!mounted) return;
      final idx = _msgs.indexWhere((m) => m.msgId == tempId);
      if (idx >= 0) {
        setState(() => _msgs[idx] = sent); // 回执替换临时气泡
      }
      if (_replyTarget != null) {
        setState(() => _replyTarget = null); // 发送成功清引用条
      }
      // 回执落库（含服务端 msg_id/created_at，保证退出重进不丢）
      if (_myUid > 0) {
        try {
          await GroupMessageDb.instance.upsertOne(_myUid, sent);
        } catch (_) {}
      }
      _markRead();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _msgs.removeWhere((m) => m.msgId == tempId));
      _inputCtrl.text = text; // 失败回填输入框
      showAlertToast(context, e.message); // 风控拦截等
    } catch (_) {
      if (!mounted) return;
      setState(() => _msgs.removeWhere((m) => m.msgId == tempId));
      _inputCtrl.text = text;
      showAlertToast(context, '发送失败，请检查网络后重试');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.jumpTo(_scrollCtrl.position.maxScrollExtent);
      }
    });
  }

  // ── v2.9.16 图片消息（先审后发，方案 B）─────────────────────────
  /// 选图 → 双分支压缩（photo q65≤150KB / screenshot q80≤200KB + 缩略图）
  /// → 插入「审核中」占位气泡 → PUT 直传 chat/ → 服务端 moderateImage 通过才落库。
  /// 不通过/超时：气泡转失败态（不落库为已发送，可重试或删除），不自动放行。
  Future<void> _pickAndSendImage() async {
    if (_sending || _pickingImage) return;
    setState(() => _pickingImage = true);
    try {
      final XFile? f =
          await ImagePicker().pickImage(source: ImageSource.gallery);
      if (f == null) return;
      final Uint8List raw = await f.readAsBytes();
      final ChatImagePrepared p;
      try {
        p = await ChatImageService.instance.prepare(raw);
      } catch (_) {
        if (mounted) showAlertToast(context, '图片处理失败，请换一张试试');
        return;
      }
      if (!mounted) return;
      await _sendImage(p);
    } finally {
      if (mounted) setState(() => _pickingImage = false);
    }
  }

  Future<void> _sendImage(ChatImagePrepared p) async {
    final tempId = -DateTime.now().millisecondsSinceEpoch;
    final pending = GroupImagePayload(
        key: '',
        thumbKey: '',
        w: p.width,
        h: p.height,
        branch: p.branch,
        status: 'pending');
    final temp = CloudGroupMessage(
      msgId: tempId,
      groupId: widget.groupId,
      senderUid: _myUid,
      senderName: '我',
      content: jsonEncode(pending.toJson()),
      createdAt: DateTime.now().millisecondsSinceEpoch,
      msgType: 'image',
    );
    setState(() {
      _msgs.add(temp);
      _pendingImg[tempId] = p;
    });
    _scrollToBottom();
    try {
      // 上传原图+缩略图 → 服务端同步审核（通过才落库返回回执）
      final keys = await ChatImageService.instance.upload(p);
      final sent = await _api.sendGroupImage(widget.groupId,
          key: keys.key,
          thumbKey: keys.thumbKey,
          w: p.width,
          h: p.height,
          branch: p.branch,
          replyToMsgId: _replyTarget?.msgId);
      if (!mounted) return;
      final idx = _msgs.indexWhere((m) => m.msgId == tempId);
      if (idx >= 0) {
        setState(() {
          _msgs[idx] = sent;
          _pendingImg.remove(tempId);
        });
      }
      if (_replyTarget != null) {
        setState(() => _replyTarget = null); // 发送成功清引用条
      }
      // 回执落库（含服务端 msg_id，保证退出重进不丢）
      if (_myUid > 0) {
        try {
          await GroupMessageDb.instance.upsertOne(_myUid, sent);
        } catch (_) {}
      }
      _markRead();
    } on ApiException catch (e) {
      if (!mounted) return;
      // 500=审核服务异常可重试；403=未通过审核；其余=网络/限流
      final String reason;
      if (e.code == 500 || e.message.contains('审核服务')) {
        reason = '审核服务暂时不可用，请稍后重试';
      } else if (e.message.contains('未通过审核')) {
        reason = '图片未通过审核，已发送失败';
      } else {
        reason = '发送失败，请检查网络后重试';
      }
      _failTempImage(tempId, reason);
    } catch (_) {
      if (!mounted) return;
      _failTempImage(tempId, '发送失败，请检查网络后重试');
    }
  }

  /// 发送失败态：气泡原位转为失败（保留占位与重试入口），不落库
  void _failTempImage(int tempId, String reason) {
    final idx = _msgs.indexWhere((m) => m.msgId == tempId);
    if (idx < 0) return;
    final old = _msgs[idx];
    final p = GroupImagePayload.tryParse(old.content);
    final failed = GroupImagePayload(
      key: '',
      thumbKey: '',
      w: p?.w ?? 0,
      h: p?.h ?? 0,
      branch: p?.branch ?? 'screenshot',
      status: 'failed',
      failReason: reason,
    );
    setState(() {
      _msgs[idx] = CloudGroupMessage(
        msgId: tempId,
        groupId: old.groupId,
        senderUid: old.senderUid,
        senderName: old.senderName,
        content: jsonEncode(failed.toJson()),
        createdAt: old.createdAt,
        msgType: 'image',
      );
    });
  }

  /// 失败态重试：重新走上传+审核+发送
  Future<void> _retryImage(int tempId) async {
    final p = _pendingImg[tempId];
    if (p == null) {
      // 页面重建等场景原图字节已失 → 提示重选
      if (mounted) showAlertToast(context, '图片缓存已失效，请重新选择发送');
      _removeTempImage(tempId);
      return;
    }
    setState(() => _msgs.removeWhere((m) => m.msgId == tempId));
    await _sendImage(p);
  }

  void _removeTempImage(int tempId) {
    setState(() {
      _msgs.removeWhere((m) => m.msgId == tempId);
      _pendingImg.remove(tempId);
    });
  }

  @override
  Widget build(BuildContext context) {
    final name = _info?.groupName ?? '';
    final memberCount = _info?.memberCount ?? 0;
    final tags = _info?.tags ?? '';
    final topPad = MediaQuery.of(context).padding.top;

    return Scaffold(
      backgroundColor: AppColors.abyss,
      body: Column(
        children: [
          // 顶栏：返回 + 群名 + 船员总数副标题（不用 SafeArea，手动处理状态栏 padding）
          Container(
            padding: EdgeInsets.fromLTRB(8, topPad + 6, 8, 6),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.arrow_back_ios, size: 20, color: AppColors.gold),
                  onPressed: () => Navigator.pop(context),
                ),
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'CREW · $memberCount 名船员',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.gold,
                          letterSpacing: 1,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 48),
              ],
            ),
          ),
          // 消息列表（v2.9.14：本地秒渲染，本地空时轻量空态文案，不全屏转圈）
          Expanded(
            child: GestureDetector(
              // 表情面板打开时：点击列表空白区收起面板（阶段6 关闭交互）。
              // translucent 不抢气泡 tap/查看器/长按菜单手势（子优先），
              // 滑动为 drag 手势不触发 onTap → 滑列表不强制关闭面板。
              onTap: _showEmojiPanel
                  ? () => setState(() => _showEmojiPanel = false)
                  : null,
              behavior: HitTestBehavior.translucent,
            child: ListView(
                    controller: _scrollCtrl,
                    reverse: false,
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
                    children: [
                      // 顶部加载中指示（上拉历史）
                      if (_loadingOlder)
                        const Padding(
                          padding: EdgeInsets.all(12),
                          child: Center(
                              child: SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                      color: AppColors.gold, strokeWidth: 2))),
                        ),
                      // .grp-chat-info 居中信息条（船员总数 + 标签）
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 20),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: AppColors.card,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.cardBorder),
                          boxShadow: AppColors.cardShadow,
                        ),
                        child: Text(
                          tags.isNotEmpty ? '👥 $memberCount 名船员 · $tags' : '👥 $memberCount 名船员',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textTertiary,
                          ),
                        ),
                      ),
                      if (_msgs.isEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 40),
                          child: Center(
                            child: Text(
                                _loading ? '正在打捞海域消息…' : '还没有消息，来说第一句吧',
                                style: const TextStyle(color: AppColors.textTertiary, fontSize: 13)),
                          ),
                        ),
                      ..._msgs.map((m) {
                        final GlobalKey k =
                            _bubbleKeys.putIfAbsent(m.msgId, () => GlobalKey());
                        return GestureDetector(
                          key: k,
                          onLongPress: () => _showMsgActions(m),
                          // 高亮闪烁：点引用块定位时短暂描边（透明描边占位防跳动）
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: _hlMsgId == m.msgId
                                    ? AppColors.gold
                                    : const Color(0x00000000),
                                width: 2,
                              ),
                            ),
                            child: _MsgBubble(
                              msg: m,
                              mine: m.senderUid == _myUid,
                              reply: _resolveReply(m),
                              onQuoteTap: _scrollToQuoted,
                              onRetryImage: _retryImage,
                              onRemoveTempImage: _removeTempImage,
                            ),
                          ),
                        );
                      }),
                    ],
              ),
                  ),
          ),
          // .gc-input-bar 底部 sticky 输入栏（180deg transparent→abyss 30%）
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x0004101F), AppColors.abyss],
                stops: [0, 0.3],
              ),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                // v2.9.16 输入栏改版（参考微信/X）：
                // [图片][多行输入框][表情][发送] —— 图标 32dp 固定、间距 8dp、
                // 多行折行（1→4 行，上限内部滚动）、发送键固定底部不随增高变形
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // v2.9.16 阶段2 引用条：昵称 + 摘要（图片用 thumbKey 小缩略图）
                    if (_replyTarget != null) _buildQuoteBar(),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    // 图片入口（32dp 视觉，选图 → 压缩 → 先审后发）
                    _InputIcon(
                      onTap: _pickingImage ? null : _pickAndSendImage,
                      iconChild: _pickingImage
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                  color: AppColors.gold, strokeWidth: 2))
                          : const Icon(Icons.image_outlined,
                              size: 22, color: AppColors.gold),
                    ),
                    const SizedBox(width: 4),
                    // 表情入口（32dp 视觉，弹/收表情面板，与软键盘互斥）
                    _InputIcon(
                      icon: _showEmojiPanel
                          ? Icons.keyboard_alt_outlined
                          : Icons.emoji_emotions_outlined,
                      onTap: _toggleEmojiPanel,
                    ),
                    const SizedBox(width: 8),
                    // .gc-input flex:1 圆角18 半透黑底；多行自适应 1→4 行
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0x59000000), // rgba(0,0,0,.35)
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: AppColors.cardBorder),
                          boxShadow: AppColors.cardShadow,
                        ),
                        child: TextField(
                          controller: _inputCtrl,
                          focusNode: _inputFocus,
                          onTap: () {
                            // 回输入框：收表情面板，弹回键盘
                            if (_showEmojiPanel) {
                              setState(() => _showEmojiPanel = false);
                            }
                          },
                          onTapOutside: unfocusOnTapOutside, // 点空白收起键盘（v2.9.13）
                          onChanged: (t) => setState(() => _canSend = t.trim().isNotEmpty),
                          style: const TextStyle(color: AppColors.textPrimary, fontSize: 14),
                          keyboardType: TextInputType.multiline,
                          textInputAction: TextInputAction.newline,
                          minLines: 1,
                          maxLines: 4, // 上限 4 行，超出输入框内部滚动
                          decoration: const InputDecoration(
                            hintText: '说点什么...',
                            hintStyle: TextStyle(color: AppColors.textHint),
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding:
                                EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // .gc-send 金色渐变按钮（固定尺寸随底部对齐，不随输入框增高变化）
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: GestureDetector(
                        onTap: (_canSend && !_sending) ? _send : null,
                        child: Opacity(
                          opacity: (_canSend && !_sending) ? 1.0 : 0.4,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 10),
                            decoration: BoxDecoration(
                              gradient: AppColors.btnGoldGradient,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Text(
                              _sending ? '发送中' : '发送',
                              style: const TextStyle(
                                color: AppColors.goldBtnText,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                  ],
                ),
              ),
            ),
          ),
          // v2.9.16 阶段6 表情选择器：仿微信/Line（顶部分组 tab + 网格平铺 + 原生 emoji 并入）
          if (_showEmojiPanel) _buildStickerPanel(),
        ],
      ),
    );
  }
}

/// v2.9.16 阶段6 表情气泡：单张表情 asset（随包 = 本地缓存命中），无文字混排
class _StickerBody extends StatelessWidget {
  final CloudGroupMessage msg;
  const _StickerBody({required this.msg});

  @override
  Widget build(BuildContext context) {
    final GroupStickerPayload? p = msg.stickerPayload;
    final String? path = (p == null || p.packageId.isEmpty)
        ? null
        : stickerAssetPath(p.packageId, p.stickerId);
    Widget placeholder() => Container(
          width: 88,
          height: 66,
          alignment: Alignment.center,
          child: const Text('[表情]',
              style: TextStyle(fontSize: 12, color: AppColors.textHint)),
        );
    if (path == null) return placeholder();
    return Image.asset(path,
        width: 88,
        height: 88,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => placeholder());
  }
}

/// v2.9.16 输入栏 32dp 小图标按钮（图片/表情入口，间距收紧不挤占输入框）
class _InputIcon extends StatelessWidget {
  final IconData? icon; // null 图标位由调用方放 spinner（图片压缩中态）
  final Widget? iconChild;
  final VoidCallback? onTap;
  const _InputIcon({required this.onTap, this.icon, this.iconChild})
      : assert(icon != null || iconChild != null);

  @override
  Widget build(BuildContext context) {
    Widget inner = iconChild ??
        Icon(icon, size: 22, color: AppColors.gold);
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        // bottom 7：图片/表情图标整体上移 ~3dp，中轴对齐发送键（视觉微调）
        padding: const EdgeInsets.only(bottom: 7, left: 5, right: 5),
        child: SizedBox(width: 26, height: 26, child: Center(child: inner)),
      ),
    );
  }
}

/// H5 .gc-ava — 34×34 圆形金色渐变，深色加粗文字（云端头像缺失时首字兜底）
/// 点击 → 发送者船长主页（自己头像=访客视角公开预览，与 @跳转规则一致）
class _Avatar extends StatelessWidget {
  final String? avatar;
  final String name;
  final int uid;
  final bool closed; // v2.9.11：已注销成员（点击无响应）
  const _Avatar({this.avatar, required this.name, required this.uid, this.closed = false});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        // v2.9.11 账号注销：已注销成员点击无响应
        if (closed) return;
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => UserProfilePage(uid: uid)),
        );
      },
      child: UserAvatar(
        avatar: avatar,
        fallbackText: name,
        size: 34,
        fontSize: 14,
      ),
    );
  }
}

/// H5 .gc-list 内的消息气泡 — mine / other 两态（布局沿用现有 UI）
/// v2.9.16：msgType=='image' 走图片三态体（审核中/正常缩略图/发送失败），
/// 点击缩略图进群聊内置轻量查看器（key 基签名渲染，与帖子查看器 postId 基不同链路）
class _MsgBubble extends StatelessWidget {
  final CloudGroupMessage msg;
  final bool mine;
  final ReplyDigest? reply; // 阶段2 引用摘要（parent 已解析，含本地回查）
  final void Function(int msgId)? onQuoteTap; // 点引用块 → 定位高亮
  final Future<void> Function(int tempId)? onRetryImage;
  final void Function(int tempId)? onRemoveTempImage;
  const _MsgBubble({
    required this.msg,
    required this.mine,
    this.reply,
    this.onQuoteTap,
    this.onRetryImage,
    this.onRemoveTempImage,
  });

  @override
  Widget build(BuildContext context) {
    // v2.9.16 阶段3 撤回墓碑：灰色系统提示，不展示原内容（引用块经 digest 已降级）
    if (msg.revokedAt != null) {
      return Container(
        margin: const EdgeInsets.only(bottom: 12),
        width: double.infinity,
        alignment: Alignment.center,
        child: Text('${msg.senderName} 撤回了一条消息',
            style: const TextStyle(
                fontSize: 12, color: AppColors.textHint)),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        // .gc-bubble max-width:72%
        final maxBubbleWidth = constraints.maxWidth * 0.72;

        // 消息体：text 直出 / image 三态体 / sticker 表情体
        final Widget body;
        if (msg.msgType == 'image') {
          body = _ImageMsgBody(
            msg: msg,
            maxWidth: maxBubbleWidth,
            onRetry: onRetryImage,
            onRemove: onRemoveTempImage,
          );
        } else if (msg.msgType == 'sticker') {
          body = _StickerBody(msg: msg);
        } else if (PostShareMsgCard.isPostShareText(msg.content)) {
          // v3.x 帖子分享卡片：点击 → App 内打开帖子详情（长按复制仍由外层气泡承接）
          body = PostShareMsgCard(
            content: msg.content,
            textColor: mine ? AppColors.goldBtnText : AppColors.ink,
          );
        } else {
          // 阶段5：文本含 http/https → 链接蓝色可点（白名单直开/非白名单弹窗）
          final TextStyle base = TextStyle(
            fontSize: 14,
            height: 1.5,
            color: mine ? AppColors.goldBtnText : AppColors.ink,
          );
          body = kUrlPattern.hasMatch(msg.content)
              ? LinkifiedText(
                  text: msg.content,
                  baseStyle: base,
                  onLinkTap: openExternalLink,
                )
              : Text(msg.content, style: base);
        }

        // 阶段2：引用块嵌在气泡顶部（文字/图片通用）
        final Widget content = (reply == null)
            ? body
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _quoteBlock(),
                  body,
                ],
              );

        // 图片/表情消息体：外层不加装饰边框（视觉层级一致）
        final bool imgBody =
            msg.msgType == 'image' || msg.msgType == 'sticker';
        // 发送失败的图片：外层不再套金渐变（视觉层级让给失败卡片）
        final bool failedImage = msg.msgType == 'image' &&
            (GroupImagePayload.tryParse(msg.content)?.status == 'failed');

        if (mine) {
          // .gc-msg.mine bubble 在左，avatar 在右
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxBubbleWidth),
                  child: Container(
                    padding: imgBody
                        ? EdgeInsets.zero
                        : const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
                    decoration: failedImage
                        ? null
                        : imgBody
                            ? BoxDecoration(
                                borderRadius: BorderRadius.circular(14),
                                boxShadow: AppColors.cardShadow,
                              )
                            : BoxDecoration(
                                gradient:
                                    AppColors.btnGoldGradient, // 己方气泡金色（既定规范）
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color:
                                      const Color(0x40FFFFFF), // rgba(255,255,255,.25)
                                ),
                                boxShadow: AppColors.cardShadow,
                              ),
                    child: content,
                  ),
                ),
                const SizedBox(width: 8),
                _Avatar(avatar: msg.senderAvatar, name: msg.senderName, uid: msg.senderUid, closed: msg.senderClosed),
              ],
            ),
          );
        }

        // .gc-msg 默认 avatar 在左，bubble 在右
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Avatar(avatar: msg.senderAvatar, name: msg.senderName, uid: msg.senderUid, closed: msg.senderClosed),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxBubbleWidth),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Text(
                        msg.senderName,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.gold,
                        ),
                      ),
                    ),
                    Container(
                      padding: imgBody
                          ? EdgeInsets.zero
                          : const EdgeInsets.symmetric(
                              horizontal: 13, vertical: 9),
                      decoration: imgBody
                          ? BoxDecoration(
                              color: AppColors.parchment, // 对方气泡浅米色（既定规范）
                              borderRadius: BorderRadius.circular(14),
                              boxShadow: AppColors.cardShadow,
                            )
                          : BoxDecoration(
                              color: AppColors.parchment, // 对方气泡浅米色（既定规范）
                              borderRadius: BorderRadius.circular(14),
                              border:
                                  Border.all(color: const Color(0x1AFFFFFF)),
                              boxShadow: AppColors.cardShadow,
                            ),
                      child: content,
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
  /// 阶段2 引用块：气泡顶部摘要条（左竖线样式），三降级：
  /// 已撤回 → 「原消息已被撤回」；服务端查不到 → 「原消息已被删除」；
  /// 图片过期（thumbKey 404/空）→ 「图片已过期」灰块，不拉原图。
  /// 点击 → 定位滚动原消息并高亮（降级态不可点）
  Widget _quoteBlock() {
    final ReplyDigest r = reply!;
    final Widget inner;
    if (r.missing) {
      inner = const Text('原消息已被删除',
          style: TextStyle(fontSize: 12, color: Color(0xB3000000)));
    } else if (r.revoked) {
      inner = const Text('原消息已被撤回',
          style: TextStyle(fontSize: 12, color: Color(0xB3000000)));
    } else if (r.msgType == 'image') {
      inner = FutureBuilder<String?>(
        future: (r.thumbKey == null || r.thumbKey!.isEmpty)
            ? Future<String?>.value(null)
            : MediaSignCache.instance.urlForKey(r.thumbKey!),
        builder: (context, snap) {
          final url = snap.data;
          if (url == null || url.isEmpty) return _quoteExpiredThumb();
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: ChatNetworkImage(
                  url: url,
                  width: 26,
                  height: 26,
                  fit: BoxFit.cover,
                  errorWidget: _quoteExpiredThumb(),
                ),
              ),
              const SizedBox(width: 6),
              const Text('[图片]',
                  style: TextStyle(fontSize: 12, color: Color(0xB3000000))),
            ],
          );
        },
      );
    } else {
      inner = Text(
        '${r.senderName}:${r.excerpt}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 12, color: Color(0xB3000000)),
      );
    }
    return GestureDetector(
      onTap: (r.missing || r.revoked)
          ? null
          : () => onQuoteTap?.call(r.msgId),
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: const Color(0x1A000000),
          borderRadius: BorderRadius.circular(6),
        ),
        child: inner,
      ),
    );
  }

  Widget _quoteExpiredThumb() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0x33000000),
          borderRadius: BorderRadius.circular(4),
        ),
        child: const Text('图片已过期',
            style: TextStyle(fontSize: 11, color: Color(0x99FFFFFF))),
      );

}

/// v2.9.16 图片消息体三态（先审后发方案 B）：
/// ① pending：占位「图片审核中…」+ 转圈，不可点、不显示预览
/// ② 正常：thumbKey 签名 URL 缩略图（比例随 w/h），点击进轻量查看器；
///    加载失败/资源被生命周期删除（404）→「图片已过期」占位，不报错不转圈
/// ③ failed（仅本地临时气泡 msgId<0）：失败文案 + 重试/删除，本地不落库
class _ImageMsgBody extends StatelessWidget {
  final CloudGroupMessage msg;
  final double maxWidth;
  final Future<void> Function(int tempId)? onRetry;
  final void Function(int tempId)? onRemove;
  const _ImageMsgBody({
    required this.msg,
    required this.maxWidth,
    this.onRetry,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final p = GroupImagePayload.tryParse(msg.content);
    if (p == null) return _expiredBox(); // 解析失败防御 → 占位

    // 本地临时三态
    if (p.status == 'pending') {
      return Container(
        width: 180,
        height: 120,
        color: AppColors.card,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: const [
            SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                    color: AppColors.gold, strokeWidth: 2)),
            SizedBox(height: 8),
            Text('图片审核中…',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          ],
        ),
      );
    }
    if (p.status == 'failed') {
      // v2.9.16 视觉修订二：失败卡片整体去金色 —— 极深蓝黑不透明底板 +
      // 克制红橙警示描边/标题 + 暖白正文；主按钮深色填充+红橙描边、
      // 次按钮深灰底暖白字（仅配色与层级，文案/回调/状态流转/间距规范不变）
      return Container(
        width: 220,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFF121C2C), // 极深蓝黑底板（不透明，不糊底）
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0x4DF0704F)), // 克制红橙描边（30%）
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Container(
                width: 6,
                height: 6,
                decoration: const BoxDecoration(
                  color: Color(0xFFF0704F),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              const Text('发送失败',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFFF8A70))),
            ]),
            const SizedBox(height: 6),
            Text(p.failReason ?? '发送失败，请稍后重试',
                style: const TextStyle(
                    fontSize: 13,
                    height: 1.5,
                    color: AppColors.textPrimary)),
            const SizedBox(height: 10),
            Row(children: [
              // 主按钮：深色填充 + 红橙描边高亮（重试）
              GestureDetector(
                onTap: () => onRetry?.call(msg.msgId),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1D3145),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFF0704F)),
                  ),
                  child: const Text('重试',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary)),
                ),
              ),
              const SizedBox(width: 10),
              // 次按钮：深灰底 + 暖白文字（删除），弱化但可辨
              GestureDetector(
                onTap: () => onRemove?.call(msg.msgId),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2A3442),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text('删除',
                      style: TextStyle(
                          fontSize: 12, color: Color(0xFFC6D2E2))),
                ),
              ),
            ]),
          ],
        ),
      );
    }

    // 正常消息：thumbKey 签名缩略图
    final int w = p.w > 0 ? p.w : 600;
    final int h = p.h > 0 ? p.h : 400;
    final double imgW = maxWidth.clamp(120.0, 220.0).toDouble();
    final double imgH = (imgW * h / w).clamp(90.0, 240.0).toDouble();

    if (p.expired) return _expiredBox();

    return GestureDetector(
      onTap: () => _openViewer(context, p, msg),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: FutureBuilder<String?>(
          future: MediaSignCache.instance.urlForKey(p.thumbKey),
          builder: (context, snap) {
            final url = snap.data;
            if (snap.connectionState == ConnectionState.waiting && url == null) {
              return Container(
                  width: imgW,
                  height: imgH,
                  color: AppColors.card,
                  child: const Center(
                      child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                              color: AppColors.gold, strokeWidth: 2))));
            }
            if (url == null || url.isEmpty) return _expiredBox(width: imgW, height: imgH);
            // 磁盘缓存缩略图（ChatImageCacheManager，4 天 TTL 兜底淘汰，
            // 404 → errorWidget 灰块）；重启后直接读本地不再重下
            return ChatNetworkImage(
              url: url,
              width: imgW,
              height: imgH,
              fit: BoxFit.cover,
              // OSS 对象已被 7 天生命周期删除 → 签名 URL 仍可签但 GET 404 → 占位
              errorWidget: _expiredBox(width: imgW, height: imgH),
            );
          },
        ),
      ),
    );
  }

  Widget _expiredBox({double? width, double? height}) {
    return Container(
      width: width ?? 180,
      height: height ?? 120,
      color: AppColors.card,
      alignment: Alignment.center,
      child: const Text('图片已过期',
          style: TextStyle(fontSize: 12, color: AppColors.textHint)),
    );
  }

  /// 群聊轻量全屏查看器：key 基签名渲染（MediaSignCache.urlForKey），
  /// InteractiveViewer 捏合缩放；与帖子查看器（postId 基 media/sign）不同链路
  /// v2.0.7：长按支持保存到相册（复用 ImageSaveService 水印保存链路）；
  /// 水印溯源用发送者信息（本地乐观消息 senderName='我' → 传 null 回退「船长+uid」）
  void _openViewer(BuildContext context, GroupImagePayload p, CloudGroupMessage msg) {
    Navigator.of(context).push(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _ChatImageViewer(
        ossKey: p.key,
        senderUid: msg.senderUid,
        senderNickname: msg.senderName == '我' ? null : msg.senderName,
      ),
    ));
  }
}

/// 群聊图片全屏查看器（阶段 1 最小可用版）
/// v2.0.7：长按弹出「保存图片 / 取消」，保存复用 ImageSaveService
/// （下载原图→发送者水印合成→gal 入库，权限由 gal 自动请求、异常全兜底），
/// 与港口帖子图片保存同一套代码；图片未加载完成/已过期时不给保存入口
class _ChatImageViewer extends StatefulWidget {
  final String ossKey;
  final int senderUid; // 水印溯源（保存人无关，固定发送者）
  final String? senderNickname; // 空 → 水印回退「船长+uid」
  const _ChatImageViewer({
    required this.ossKey,
    required this.senderUid,
    this.senderNickname,
  });
  @override
  State<_ChatImageViewer> createState() => _ChatImageViewerState();
}

class _ChatImageViewerState extends State<_ChatImageViewer>
    with TickerProviderStateMixin {
  bool _saving = false; // 保存防重入

  // ── 双击放大/还原（2027-01-02 对齐帖子查看器，方案 A）──
  // 平移边界修复根因：子组件必须撑满视口（width/height: double.infinity），
  // InteractiveViewer 的拖动边界=子组件场景尺寸，原图固有尺寸子组件会把
  // 平移钳在原图框内（大厂手感=放大后可全屏自由平移）
  final TransformationController _transform = TransformationController();
  TapDownDetails? _doubleTapDetails;
  AnimationController? _animCtrl;

  @override
  void dispose() {
    _animCtrl?.dispose();
    _transform.dispose();
    super.dispose();
  }

  void _onDoubleTapDown(TapDownDetails d) => _doubleTapDetails = d;

  void _onDoubleTap() {
    if (_transform.value.getMaxScaleOnAxis() > 1.05) {
      _animateTransform(Matrix4.identity()); // 已放大 → 还原
    } else {
      const double zoom = 2.5;
      final pos = _doubleTapDetails?.localPosition ?? Offset.zero;
      // 以双击点为锚放大：M = T(-p·(s-1)) · S(s)（显式构造，避免弃用 API）
      final tx = -pos.dx * (zoom - 1);
      final ty = -pos.dy * (zoom - 1);
      _animateTransform(Matrix4(
        zoom, 0, 0, tx,
        0, zoom, 0, ty,
        0, 0, 1, 0,
        0, 0, 0, 1,
      ));
    }
  }

  void _animateTransform(Matrix4 target) {
    _animCtrl?.dispose();
    final ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 200));
    _animCtrl = ctrl;
    final anim = Matrix4Tween(begin: _transform.value, end: target)
        .animate(CurvedAnimation(parent: ctrl, curve: Curves.easeOut));
    anim.addListener(() => _transform.value = anim.value);
    ctrl.forward();
  }

  // ── 长按保存图片（与帖子查看器同款交互）──────────────────

  void _showSaveSheet(String url) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF0B1220),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (BuildContext sheetCtx) {
        return SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ListTile(
              leading: const Icon(Icons.save_alt_outlined, color: Color(0xFFEAF2FF)),
              title: const Text('保存图片',
                  style: TextStyle(color: Color(0xFFEAF2FF), fontSize: 16)),
              subtitle: const Text('保存的图片带水印',
                  style: TextStyle(color: AppColors.textHint, fontSize: 12)),
              onTap: () {
                Navigator.of(sheetCtx).pop();
                _saveImage(url);
              },
            ),
            ListTile(
              leading: const Icon(Icons.close, color: AppColors.textSecondary),
              title: const Text('取消',
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 16)),
              onTap: () => Navigator.of(sheetCtx).pop(),
            ),
            const SizedBox(height: 8),
          ]),
        );
      },
    );
  }

  Future<void> _saveImage(String url) async {
    if (_saving) return; // 防重复触发
    _saving = true;
    final String? error = await ImageSaveService.saveWithWatermark(
      url,
      posterUid: widget.senderUid,
      posterNickname: widget.senderNickname,
    );
    _saving = false;
    if (!mounted) return;
    if (error == null) {
      showSuccessToast(context, '已保存到相册');
    } else {
      showAlertToast(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Colors.white70),
        elevation: 0,
      ),
      body: FutureBuilder<String?>(
        future: MediaSignCache.instance.urlForKey(widget.ossKey),
        builder: (context, snap) {
          final url = snap.data;
          if (snap.connectionState == ConnectionState.waiting && url == null) {
            return const Center(
                child: CircularProgressIndicator(color: AppColors.gold));
          }
          if (url == null || url.isEmpty) {
            return const Center(
                child: Text('图片已过期',
                    style: TextStyle(color: Colors.white70, fontSize: 14)));
          }
          // 对齐帖子查看器结构（2027-01-02 方案 A）：InteractiveViewer 铺满
          // body + 子组件撑满视口（width/height: double.infinity + contain），
          // 平移边界=全屏 → 放大后可全屏自由平移；双击锚点放大/还原；
          // 长按保存与捏合/双击互不冲突（独立识别器）
          return InteractiveViewer(
            transformationController: _transform,
            minScale: 1.0,
            maxScale: 5,
            child: GestureDetector(
              onDoubleTapDown: _onDoubleTapDown,
              onDoubleTap: _onDoubleTap,
              onLongPress: () => _showSaveSheet(url),
              child: SizedBox.expand(
                // 磁盘缓存大图（viewer 模式 1080 副本，黑底零淡入命中秒显）；
                // 仅点开时挂载加载，不随列表预加载；404 → 过期文字。
                // 长按保存：签名 URL 就绪才挂手势（未加载/过期无保存入口）
                child: ChatNetworkImage(
                  url: url,
                  fit: BoxFit.contain,
                  width: double.infinity,
                  height: double.infinity,
                  viewerMode: true,
                  errorWidget: const Text('图片已过期',
                      style: TextStyle(color: Colors.white70, fontSize: 14)),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
