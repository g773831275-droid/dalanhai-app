import 'dart:async';

import 'package:flutter/material.dart';

import '../services/cloud_api.dart';
import '../services/cloud_models.dart';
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
  final _scrollCtrl = ScrollController();
  final List<CloudGroupMessage> _msgs = [];
  CloudGroupInfo? _info;
  int _myUid = 0;
  bool _loading = true;
  bool _loadingOlder = false;
  bool _reachedEnd = false;
  bool _sending = false;
  bool _canSend = false;
  int _pollSeq = 0;
  Timer? _poll;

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
    _scrollCtrl.dispose();
    super.dispose();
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
      // 保持当前阅读位置：加载后向下补偿新增行高
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollCtrl.hasClients) {
          _scrollCtrl.jumpTo((_scrollCtrl.position.maxScrollExtent - _scrollCtrl.position.pixels) < 0
              ? 0
              : _scrollCtrl.position.maxScrollExtent - _scrollCtrl.position.pixels + 80);
        }
      });
    } on ApiException {
      // 静默（可再次触发）
    } finally {
      if (mounted) setState(() => _loadingOlder = false);
    }
  }

  /// 10s 轮询：拉最新 20 条 → 按msg_id upsert 进本地库 → 合并尾部新消息
  /// （无 WebSocket，第一版轮询；轮询失败静默保留本地数据不清空）
  Future<void> _pollNew() async {
    _pollSeq++;
    final seq = _pollSeq;
    try {
      final latest = await _api.fetchGroupMessages(widget.groupId);
      if (!mounted || seq != _pollSeq) return;
      if (mounted) setState(() => _loading = false); // 后台首拉完成
      // 落库（INSERT OR REPLACE，本地已有按 msg_id 覆盖不产生重复）
      if (_myUid > 0) {
        try {
          await GroupMessageDb.instance.upsertAll(_myUid, latest);
        } catch (_) {
          // 库异常不阻塞内存渲染
        }
      }
      final known = _msgs.map((m) => m.msgId).toSet();
      final fresh =
          latest.where((m) => m.msgId > 0 && !known.contains(m.msgId)).toList();
      if (fresh.isNotEmpty) {
        // v2.9.14：合并后整体按 msg_id 重排——窗口下滑卷进来的旧消息归位，
        // 不再尾部堆叠（去重靠 known set，排序在其后）
        setState(() {
          _msgs
            ..addAll(fresh)
            ..sort(_msgIdOrder);
        });
        _scrollToBottom();
        _markRead(); // 页面在前台打开即已读
      }
    } on ApiException {
      // 静默：断网/超时保留本地数据，不报错、不清空、不转圈
      if (mounted) setState(() => _loading = false);
    }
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
    );
    setState(() => _msgs.add(temp));
    _scrollToBottom();
    try {
      final sent = await _api.sendGroupMessage(widget.groupId, text);
      if (!mounted) return;
      final idx = _msgs.indexWhere((m) => m.msgId == tempId);
      if (idx >= 0) {
        setState(() => _msgs[idx] = sent); // 回执替换临时气泡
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
                      ..._msgs.map((m) => _MsgBubble(
                            msg: m,
                            mine: m.senderUid == _myUid,
                          )),
                    ],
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
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                child: Row(
                  children: [
                    // .gc-input flex:1 圆角18 半透黑底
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
                          onTapOutside: unfocusOnTapOutside, // 点空白收起键盘（v2.9.13）
                          onChanged: (t) => setState(() => _canSend = t.trim().isNotEmpty),
                          style: const TextStyle(color: AppColors.textPrimary, fontSize: 14),
                          decoration: const InputDecoration(
                            hintText: '说点什么...',
                            hintStyle: TextStyle(color: AppColors.textHint),
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                          ),
                          onSubmitted: (_) => _send(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // .gc-send 金色渐变按钮（空内容置灰不可点击）
                    GestureDetector(
                      onTap: (_canSend && !_sending) ? _send : null,
                      child: Opacity(
                        opacity: (_canSend && !_sending) ? 1.0 : 0.4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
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
                  ],
                ),
              ),
            ),
          ),
        ],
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
class _MsgBubble extends StatelessWidget {
  final CloudGroupMessage msg;
  final bool mine;
  const _MsgBubble({required this.msg, required this.mine});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // .gc-bubble max-width:72%
        final maxBubbleWidth = constraints.maxWidth * 0.72;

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
                    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
                    decoration: BoxDecoration(
                      gradient: AppColors.btnGoldGradient, // 己方气泡金色（既定规范）
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: const Color(0x40FFFFFF), // rgba(255,255,255,.25)
                      ),
                      boxShadow: AppColors.cardShadow,
                    ),
                    child: Text(
                      msg.content,
                      style: const TextStyle(
                        fontSize: 14,
                        height: 1.5,
                        color: AppColors.goldBtnText,
                      ),
                    ),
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
                      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
                      decoration: BoxDecoration(
                        color: AppColors.parchment, // 对方气泡浅米色（既定规范）
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0x1AFFFFFF)),
                        boxShadow: AppColors.cardShadow,
                      ),
                      child: Text(
                        msg.content,
                        style: const TextStyle(
                          fontSize: 14,
                          height: 1.5,
                          color: AppColors.ink,
                        ),
                      ),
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
}
