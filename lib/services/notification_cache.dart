import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'cloud_models.dart';

/// 闹市五入口列表缓存（v2.9.14 内存保活 + SWR 快照）
///
/// 通知（4 类互动）与私信会话两套结构、同一套原则：
/// - **内存保活**（阶段1）：Map 按 `<uid>:<type>` / `<uid>:dmconv` 保活，
///   同会话切入口秒开零转圈；冷启动自然为空，由快照兜底。
/// - **SWR 快照**（阶段2）：prefs 落盘完整列表项（含 read 字段 + fetchedAt），
///   键 `dalanhai_notif_snap_<uid>_<type>` / `dalanhai_dm_conv_snap_<uid>`，
///   杀进程重开毫秒级先渲染快照，后台拉新无感替换。
/// - **uid 隔离**：键全含 uid，换号不可见不串号；登出 [clearMem] 清内存，
///   快照留盘（同号重登秒命中，异 uid 物理不可见）。
/// - **合并策略**（阶段3）：服务端无 after 增量游标（page/size offset 分页）
///   → 退化为「全量拉取 + 快照先渲染替换」，全量列表 id 天然唯一即去重；
///   after_id 增量留 TODO（notifications.id 全局自增，服务端加参数即可支持）。
class NotificationCache {
  NotificationCache._();

  static final NotificationCache instance = NotificationCache._();

  final Map<String, List<CloudNotification>> _notifMem = <String, List<CloudNotification>>{};
  final Map<String, List<CloudConversation>> _dmMem = <String, List<CloudConversation>>{};

  static String _notifKey(int uid, String type) => '$uid:$type';
  static const String _dmKeySuffix = ':dmconv';

  // ── 通知（4 类互动）──

  /// 内存命中（同会话切入口，零网络零磁盘）
  List<CloudNotification>? notifMem(int uid, String type) =>
      _notifMem[_notifKey(uid, type)];

  /// 水合：内存优先，回落 prefs 快照（快照反序列化后回填内存）
  Future<List<CloudNotification>?> notifSnap(int uid, String type) async {
    final cached = notifMem(uid, type);
    if (cached != null) return cached;
    if (uid <= 0) return null;
    try {
      final sp = await SharedPreferences.getInstance();
      final raw = sp.getString('dalanhai_notif_snap_${uid}_$type');
      if (raw == null) return null;
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final items = (decoded['items'] as List<dynamic>? ?? const [])
          .map((j) => CloudNotification.fromJson(j as Map<String, dynamic>))
          .toList();
      _notifMem[_notifKey(uid, type)] = items;
      return items;
    } catch (_) {
      return null; // 快照脏数据不阻塞渲染，走首拉
    }
  }

  /// 成功拉取后写内存 + 快照（完整列表项含 read 字段）
  Future<void> saveNotif(int uid, String type, List<CloudNotification> list) async {
    if (uid <= 0) return;
    _notifMem[_notifKey(uid, type)] = List.of(list);
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(
        'dalanhai_notif_snap_${uid}_$type',
        jsonEncode(<String, dynamic>{
          'fetchedAt': DateTime.now().millisecondsSinceEpoch,
          'items': list.map((n) => n.toJson()).toList(),
        }),
      );
    } catch (_) {
      // 落盘失败不影响内存保活（杀进程后才需要快照）
    }
  }

  /// 已读回写（点开条目/全部已读后调用）：内存与快照同步置 read，
  /// 切回入口不回退成未读态，与红点状态不打架
  Future<void> markNotifRead(int uid, String type, Set<int> ids) async {
    if (uid <= 0 || ids.isEmpty) return;
    final list = notifMem(uid, type);
    if (list == null) return;
    final updated = list
        .map((n) => ids.contains(n.id) ? n.withRead(true) : n)
        .toList();
    await saveNotif(uid, type, updated);
  }

  // ── 私信会话列表（独立结构，不套通知合并逻辑）──

  List<CloudConversation>? dmConvMem(int uid) => _dmMem['$uid$_dmKeySuffix'];

  Future<List<CloudConversation>?> dmConvSnap(int uid) async {
    final cached = dmConvMem(uid);
    if (cached != null) return cached;
    if (uid <= 0) return null;
    try {
      final sp = await SharedPreferences.getInstance();
      final raw = sp.getString('dalanhai_dm_conv_snap_$uid');
      if (raw == null) return null;
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final items = (decoded['items'] as List<dynamic>? ?? const [])
          .map((j) => CloudConversation.fromJson(j as Map<String, dynamic>))
          .toList();
      _dmMem['$uid$_dmKeySuffix'] = items;
      return items;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveDmConv(int uid, List<CloudConversation> list) async {
    if (uid <= 0) return;
    _dmMem['$uid$_dmKeySuffix'] = List.of(list);
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(
        'dalanhai_dm_conv_snap_$uid',
        jsonEncode(<String, dynamic>{
          'fetchedAt': DateTime.now().millisecondsSinceEpoch,
          'items': list.map((c) => c.toJson()).toList(),
        }),
      );
    } catch (_) {}
  }

  /// 登出 / 切换账号：清全部内存缓存（硬约束——避免换号看到上一个人的通知）。
  /// 快照按 uid 分键留盘：换号物理不可见，同号重登秒命中。
  void clearMem() {
    _notifMem.clear();
    _dmMem.clear();
  }
}
