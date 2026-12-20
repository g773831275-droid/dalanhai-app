import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import 'app.dart';
import 'data/data_store.dart';
import 'services/cloud_api.dart';
import 'services/cloud_models.dart' show kCloudIslandKeys;
import 'services/dm_notify_service.dart';
import 'services/iap_service.dart';
import 'services/session_store.dart';

/// v2.9.11：登录态会话边界回填打卡镜像（清残留 → 拉云端 4 岛真实值写回）。
/// 打卡真源按 uid 绑定；本地存档 dalanhai_v2 设备级单份，冷启动恢复登录态时
/// 必须重置镜像，否则新账号会读到上一账号的打卡统计。单岛失败静默跳过。
Future<void> refreshCheckinMirror(DataStore store) async {
  // v2.0.8 今日状态修复：回填期间状态未知（芯片显示获取中），全部失败标 fail
  store.setCheckinMirrorLoading(true);
  store.resetCheckinMirror();
  var ok = 0;
  for (final entry in kCloudIslandKeys.entries) {
    try {
      final d = await CloudApi.instance.fetchIslandCheckin(entry.value);
      store.syncIslandCheckins(
        entry.key,
        d.checkinDateList,
        conquered: d.isConquer,
        continueDays: d.continueDays,
        maxStreakDays: d.maxStreakDays,
        totalDays: d.totalDays,
        todayChecked: d.todayChecked, // 服务端今日状态真源（Asia/Shanghai）
        serverToday: d.today,
      );
      ok++;
    } catch (_) {
      // 单岛失败不影响其它岛；全部失败时 chip 走「同步失败」而非未打卡
    }
  }
  store.setCheckinMirrorLoading(false, ok: ok > 0);
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 初始化数据仓库（从 shared_preferences 加载本地数据）
  final store = DataStore();
  await store.load();

  // v2.7：恢复 JWT 登录态并注入 CloudApi（此后全部请求自动带 Bearer token）
  await SessionStore.instance.restore();

  // v2.9.13 bug1a：私信全局通知轮询（登录态内部自判；未登录时空转）
  unawaited(DmNotifyService.instance.start());

  // v3.2 bug2：iOS 掉单兜底 —— 全局常驻购买更新流订阅。
  // StoreKit2 的 Transaction.updates 会在启动时重推未 finish 的历史交易；
  // RewardSheet 打开期间由其内部订阅处理（避免双回调 UI 竞争），
  // 关闭状态下到达的交易（掉单重启恢复/补单）走无单号验签自动补发。
  if (Platform.isIOS) {
    InAppPurchase.instance.purchaseStream.listen((updates) {
      if (IapService.rewardSheetAttached) return; // 面板处理中，交回面板
      _verifyOrphanIap(updates);
    }, onError: (Object e) {
      debugPrint('[iap] 全局购买流异常: $e');
    });
  }

  // 2026-12-10 闪屏页改造：本地初始化（毫秒级）完成后立即 runApp 显示
  // SplashPage（Logo+转圈），网络预热改由闪屏页等待——原实现把 fetchMe/
  // refreshCheckinMirror 全阻塞在 runApp 之前，弱网下就是一段白屏/静态底图。
  runApp(GrandBlueApp(store: store, warmUp: warmUpSession(store)));
}

/// 主页基础初始化（闪屏页等待项）：冷启动校验 token 并刷新用户档案
/// （GET /api/user/me）。成功 → 本地登录态与云端档案对齐（换设备登录自动同步）；
/// 401 / 网络失败 → 静默清理或保持现状，不打断启动。
/// 超时被闪屏页兜底跳过后，本 Future 仍在后台继续跑完（增量刷新 UI）。
Future<void> warmUpSession(DataStore store) async {
  if (!SessionStore.instance.hasToken) return;
  try {
    final captain = await CloudApi.instance.fetchMe();
    if (!store.isLoggedIn || store.captain?.name != captain.displayName) {
      store.login(captain.displayName, 'phone'); // 云端档案 → 本地登录标记
    }
    // v2.9.5 修复头像重置：冷启动把云端 avatar（OSS 对象 key）回填本地
    // Captain —— 旧逻辑只 login(name) 重建对象，avatar 永远丢失，
    // 杀 App 重开后船长页/feed 头像全部回退默认首字
    if (captain.avatar.isNotEmpty) {
      store.updateAvatar(captain.avatar);
    }
    // v2.9.11：冷启动恢复登录态（含 name 相同不走 login() 的分支）——
    // 重置打卡镜像并回填当前 uid 的云端真实值（防跨账号统计残留）
    await refreshCheckinMirror(store);
  } on ApiException catch (e) {
    if (e.code == 401) {
      // token 失效：自动登出（清本地状态 → 船长闸门重新生效）
      await SessionStore.instance.clear();
      store.logout();
    }
    // 其他错误（后端未就绪/网络）→ 静默跳过，本地登录态保持
  } catch (_) {
    // 网络异常等 → 静默跳过
  }
}

/// iOS 掉单兜底（RewardSheet 关闭状态下到达的交易）：
/// 无单号验签 → 后端自动定位最近一笔同商品 UNPAID 单补发 → finish 交易。
/// 验签失败不 finish（交易保持未完成，重启后 Transaction.updates 继续重推）。
Future<void> _verifyOrphanIap(List<PurchaseDetails> updates) async {
  for (final purchase in updates) {
    if (purchase.status != PurchaseStatus.purchased &&
        purchase.status != PurchaseStatus.restored) {
      // 错误/取消等无需补单：完成交易避免反复投递
      try {
        await InAppPurchase.instance.completePurchase(purchase);
      } catch (_) {}
      continue;
    }
    // v3.2 SK2：serverVerificationData = signedTransaction JWS
    final payload = purchase.verificationData.serverVerificationData;
    if (payload.isEmpty) {
      try {
        await InAppPurchase.instance.completePurchase(purchase);
      } catch (_) {}
      continue;
    }
    try {
      await CloudApi.instance.verifyAppleIapReceipt(signedTransaction: payload);
      await InAppPurchase.instance.completePurchase(purchase);
      debugPrint('[iap] 掉单补发成功（无单号模式）');
    } catch (e) {
      debugPrint('[iap] 掉单补发验签未通过（保持未完成）: $e');
    }
  }
}
