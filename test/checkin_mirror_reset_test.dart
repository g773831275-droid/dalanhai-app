import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dalanhai_app/data/data_store.dart';
import 'package:dalanhai_app/data/island_logic.dart' as logic;

/// 2026-12-24 回归：未登录态「状态同步失败」幽灵胶囊。
/// 根因 = resetCheckinMirror 漏清 cloudToday（服务端日期戳，持久化在
/// dalanhai_v2）与 _checkinMirrorFail——登出后跨自然日 todayStateOf
/// 走「镜像过期」分支，4 个自律岛全部显示同步失败。
void main() {
  test('登出后云端日期戳与失败标记被清，todayStateOf 回退本地口径', () async {
    SharedPreferences.setMockInitialValues({});
    final store = DataStore();
    await store.load();

    // 登录态回填：镜像写入服务端"今天"（fresh 口径用动态真实今天，
    // 硬编码日期会被「镜像过期」分支正确判 fail）
    final today = logic.shanghaiTodayStr();
    store.syncIslandCheckins(
      'mind',
      [today],
      conquered: false,
      continueDays: 3,
      maxStreakDays: 5,
      totalDays: 10,
      todayChecked: true,
      serverToday: today,
    );
    expect(store.todayStateOf('mind'), TodayCheckState.checked,
        reason: '登录态镜像 fresh 时应显示已打卡');

    // 登出 → 镜像必须整体清空（含 cloudToday 日期戳）
    store.logout();
    expect(store.todayStateOf('mind'), isNot(TodayCheckState.fail),
        reason: '登出后不得因残留日期戳报「状态同步失败」');
  });

  test('持久化层回归：重载后残留日期戳不再复活', () async {
    SharedPreferences.setMockInitialValues({});
    final store = DataStore();
    await store.load();
    store.syncIslandCheckins(
      'breath',
      ['2026-12-23'],
      todayChecked: false,
      serverToday: '2026-12-23',
    );

    // 模拟跨自然日 + 登出 + 进程重启（新 DataStore 从 prefs 重载）
    store.logout();
    final reloaded = DataStore();
    await reloaded.load();
    expect(reloaded.todayStateOf('breath'), isNot(TodayCheckState.fail),
        reason: '重启后残留 cloudToday 若被持久化会再次触发镜像过期 fail');
  });

  test('回填失败标记随登出清零，游客不背登录期的同步失败', () async {
    SharedPreferences.setMockInitialValues({});
    final store = DataStore();
    await store.load();
    // 登录期一次全失败的回填（ok=false → _checkinMirrorFail=true）
    store.setCheckinMirrorLoading(false, ok: false);
    expect(store.todayStateOf('iron'), TodayCheckState.fail,
        reason: '登录态下回填全失败确实应显示同步失败（现有口径，保持不变）');

    store.logout();
    expect(store.todayStateOf('iron'), isNot(TodayCheckState.fail),
        reason: '登出清镜像后 fail 标记不得残留到未登录态');
  });

  test('时钟漂移回归：服务端镜像日期 ≥ 设备日期时信任镜像，不误报同步失败', () async {
    // 2026-12-24 真机实锤：设备时钟超前（快照恢复/时区漂移），cloudToday(服务端
    // 今天) < 设备算出的"今天" → 旧判定恒 fail 且回填无法自愈。修复后只有
    // 镜像明确落后（cloudToday < 设备今天）才判状态未知。
    SharedPreferences.setMockInitialValues({});
    final store = DataStore();
    await store.load();

    final today = logic.shanghaiTodayStr();
    final tomorrow =
        logic.dateStr(DateTime.parse(today).add(const Duration(days: 1)));
    // 模拟设备时钟慢一天：服务端日期(tomorrow) > 设备今天(today)
    store.syncIslandCheckins(
      'mind',
      [tomorrow],
      todayChecked: false,
      serverToday: tomorrow,
    );
    expect(store.todayStateOf('mind'), isNot(TodayCheckState.fail),
        reason: '服务端日期超前于设备日期时必须信任服务端镜像（真源在服务端）');

    // 模拟设备时钟快一天：cloudToday=服务端今天，设备"今天"已是明天。
    // 测试机时钟正常时此场景=正常 fresh 镜像，同样不得 fail。
    store.syncIslandCheckins(
      'breath',
      [today],
      todayChecked: true,
      serverToday: today,
    );
    expect(store.todayStateOf('breath'), TodayCheckState.checked,
        reason: '镜像与设备今天一致时走信任分支显示真值');
  });

  test('镜像明确落后于设备今天仍判过期（真跨自然日口径不回归）', () async {
    SharedPreferences.setMockInitialValues({});
    final store = DataStore();
    await store.load();
    final today = logic.shanghaiTodayStr();
    final yesterday =
        logic.dateStr(DateTime.parse(today).subtract(const Duration(days: 1)));
    store.syncIslandCheckins(
      'mind',
      [yesterday],
      todayChecked: false,
      serverToday: yesterday,
    );
    expect(store.todayStateOf('mind'), TodayCheckState.fail,
        reason: 'cloudToday 落后于今天=跨自然日未回填，状态未知口径保持');
  });
}
