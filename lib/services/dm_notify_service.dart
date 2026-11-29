import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'cloud_api.dart';
import 'cloud_models.dart' show CloudDmUnread;
import 'session_store.dart';

/// v2.9.13 bug1a：私信全局通知服务（单例）
///
/// 职责：
/// 1. 每 20s 轮询 GET /api/user/dm/unread（后端动态 COUNT，新会话首条/回复追加
///    两分支统一生效 —— 消息落库即未读+1，无需额外通知分支）
/// 2. 未读数经 [dmUnread] ValueNotifier 广播（闹市入口角标实时联动）
/// 3. 未读数上涨且接收方不在对应会话页 → 本地通知展示（前台横幅/后台通知）
///
/// 抑制规则：[activePeerId] 由 DmChatPage 设置/清除 —— 正停留在该会话页时
/// 新消息由页内轮询直接上屏，不发系统通知（避免重复打扰）。
class DmNotifyService {
  DmNotifyService._();
  static final DmNotifyService instance = DmNotifyService._();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  Timer? _timer;
  int _lastTotal = -1; // -1 = 基线未建立（首轮只记录不通知）
  int? _lastNotifiedMsgId;

  /// 未读总数广播（闹市入口/会话列表角标监听此值）
  final ValueNotifier<int> dmUnread = ValueNotifier<int>(0);

  /// 当前停留的会话页 peerId（DmChatPage 设置；null = 不在任何会话页）
  static int? activePeerId;

  bool get _loggedIn => SessionStore.instance.hasToken;

  Future<void> _ensureInit() async {
    if (_initialized) return;
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosInit = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );
    await _plugin.initialize(
      const InitializationSettings(android: androidInit, iOS: iosInit),
    );
    // Android 13+ 运行时通知权限（低版本自动授予）
    if (Platform.isAndroid) {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await android?.requestNotificationsPermission();
      await android?.createNotificationChannel(
        const AndroidNotificationChannel(
          'dm_channel',
          '私信消息',
          description: '收到新私信时的通知提醒',
          importance: Importance.high,
        ),
      );
    }
    _initialized = true;
  }

  /// 应用启动时调用（幂等）：初始化插件 + 启动轮询
  Future<void> start() async {
    try {
      await _ensureInit();
    } catch (_) {
      // 通知插件初始化失败不影响 App 运行（角标/轮询照常）
    }
    _timer ??= Timer.periodic(const Duration(seconds: 20), (_) => _poll());
    // 启动即拉一次（尽快建立基线/角标）
    _poll();
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _lastTotal = -1;
    dmUnread.value = 0;
  }

  Future<void> _poll() async {
    if (!_loggedIn) {
      if (dmUnread.value != 0) dmUnread.value = 0;
      _lastTotal = -1;
      return;
    }
    CloudDmUnread r;
    try {
      r = await CloudApi.instance.fetchDmUnread();
    } on ApiException {
      return; // 静默：下轮重试
    } catch (_) {
      return;
    }
    dmUnread.value = r.total;

    // 未读上涨 → 本地通知（不在对应会话页才打扰）
    final last = r.last;
    final grew = _lastTotal >= 0 && r.total > _lastTotal;
    _lastTotal = r.total;
    if (grew && last != null && last.msgId != _lastNotifiedMsgId) {
      _lastNotifiedMsgId = last.msgId;
      if (activePeerId != last.peerId) {
        await _show(last.peerId, last.peerNickname ?? '船长${last.peerId}', last.content);
      }
    }
  }

  Future<void> _show(int peerId, String nickname, String content) async {
    try {
      await _plugin.show(
        peerId, // 通知 id 按对方 uid（同会话新消息覆盖旧通知，不堆积）
        nickname,
        content,
        NotificationDetails(
          android: const AndroidNotificationDetails(
            'dm_channel',
            '私信消息',
            channelDescription: '收到新私信时的通知提醒',
            importance: Importance.high,
            priority: Priority.high,
            styleInformation: BigTextStyleInformation(''),
          ),
          iOS: const DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
          ),
        ),
      );
    } catch (_) {
      // 通知展示失败静默（角标已更新）
    }
  }
}
