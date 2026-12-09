import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kDebugMode;

import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

/// v2.9.13 启动时远程版本检查 + 强制更新。
///
/// version.json 由用户上传 OSS 桶根（该对象单独公共读，桶其余保持私有）：
/// ```
/// {
///   "latestVersionCode": 2,
///   "minSupportedVersionCode": 2,
///   "androidDownloadUrl": "https://idalanhai.top",
///   "iosAppStoreUrl": "https://apps.apple.com/cn/app/id6794131987"
/// }
/// ```
/// 策略调整（抬高 minSupportedVersionCode / 换下载链接）只改 OSS 上的 JSON，无需发版。
///
/// 行为约定：
/// - 版本比对用整数 versionCode（pubspec 的 +N / PackageInfo.buildNumber），不用 versionName 字符串；
/// - 本地 versionCode < minSupportedVersionCode → 返回平台对应更新链接（强制更新）；
/// - 网络失败 / HTTP 非 200 / JSON 解析失败 / 字段缺失 → 一律返回 null（fail-open，
///   正常进入 App，不卡死不报错）。
class VersionGate {
  VersionGate._();

  /// version.json 配置地址（OSS 桶根，经 ESA 回源分发）。
  /// 测试/E2E 可用 --dart-define=VERSION_CONFIG_URL=... 覆盖（仅 debug 构建生效，
  /// release 恒走生产地址，防止误连测试配置）。
  static final String _configUrl = kDebugMode
      ? const String.fromEnvironment(
          'VERSION_CONFIG_URL',
          defaultValue: 'https://idalanhai.top/version.json',
        )
      : 'https://idalanhai.top/version.json';

  /// 兜底更新链接（JSON 字段缺失/为空时使用）
  static const String _iosStoreUrl =
      'https://apps.apple.com/cn/app/id6794131987';
  static const String _androidStoreUrl = 'https://idalanhai.top';

  /// 启动检查。返回非 null = 需强制更新（值为「立即更新」应打开的链接）；
  /// 返回 null = 无需更新或检查失败（fail-open 放行）。
  ///
  /// v3.x 平台隔离（2026-12-09）：仅 Android 执行远程门比对，iOS 直接跳过——
  /// iOS 的强制升级通道从此封死（无论 build 号与 min 大小关系），配合 ASC 自动
  /// 递增 build 号双保险。存量 iOS 2.0.2 二进制无此分支，仍靠 build 号(21) > min
  /// 保证不弹窗。安卓侧行为不变：code < min 照常弹（code6→7 的未来强制走本门）。
  static Future<String?> checkForceUpdate() async {
    if (!Platform.isAndroid) return null; // 仅 Android 参与；iOS 跳过远程强制校验
    try {
      final http.Response resp = await http
          .get(Uri.parse(_configUrl))
          .timeout(const Duration(seconds: 5));
      if (resp.statusCode != 200) return null;

      final dynamic decoded = jsonDecode(utf8.decode(resp.bodyBytes));
      if (decoded is! Map<String, dynamic>) return null;
      final dynamic minCode = decoded['minSupportedVersionCode'];
      if (minCode is! int || minCode <= 0) return null;

      // 本地 versionCode（pubspec +N，整数比对）
      final PackageInfo info = await PackageInfo.fromPlatform();
      final int localCode = int.tryParse(info.buildNumber) ?? 0;
      if (localCode >= minCode) return null;

      // 平台分流取更新链接（JSON 值缺失时回落兜底常量）
      if (Platform.isIOS) {
        final dynamic u = decoded['iosAppStoreUrl'];
        return (u is String && u.isNotEmpty) ? u : _iosStoreUrl;
      }
      final dynamic a = decoded['androidDownloadUrl'];
      return (a is String && a.isNotEmpty) ? a : _androidStoreUrl;
    } catch (_) {
      // fail-open：任何异常（断网/超时/解析失败）都放行进入 App
      return null;
    }
  }

  // ═══════════════════════════════════════════════════════════════
  // Android 专属硬编码强制升级门（2026-12-09，独立于远程 version.json）
  // ═══════════════════════════════════════════════════════════════
  // 设计动机：远程 minSupportedVersionCode 是单字段全局门槛，iOS 存量包
  // （2.0.2/2.0.3）也消费它——抬远程值会连带弹 iOS 强制框。故 Android 强制
  // 升级改走客户端硬编码，version.json 全程不动，iOS 任何版本不受影响。
  //
  // 规则：仅 Android；本地 buildNumber < ANDROID_MIN_FORCE_CODE → 强制更新
  // 跳官网 APK 下载页。iOS 不进入本方法，远程门控主流程保持原样零改动。
  //
  // ⚠️ 已知边界（如实对齐）：
  // - 硬编码调整门槛需要发新版客户端（无法远程改）；
  // - 存量 Android 旧包（code3/5）不含本判断，它们不被本机制强制——
  //   老用户升级依赖自然更新/客服引导/官网公告；
  // - 当前 ANDROID_MIN_FORCE_CODE=6，code6 包自身 6≥6 放行，本门对
  //   现网任何包都不触发，纯为后续版本（code7 起）预留的强制升级通道。
  /// Android 强制升级目标 versionCode（硬编码；调整需发新版客户端）
  static const int androidMinForceCode = 6;

  /// Android 强制更新跳转地址（官网 APK 下载页）
  static const String _androidForceUrl = 'https://idalanhai.top';

  /// Android 专属强制升级检查。返回非 null = 需强制更新（跳转链接）；
  /// 非 Android 平台恒返回 null（iOS 完全不走此逻辑）。
  static Future<String?> checkAndroidForceUpdate() async {
    if (!Platform.isAndroid) return null;
    try {
      final PackageInfo info = await PackageInfo.fromPlatform();
      final int localCode = int.tryParse(info.buildNumber) ?? 0;
      if (localCode >= androidMinForceCode) return null;
      return _androidForceUrl;
    } catch (_) {
      // fail-open：与远程门控同口径，异常放行不卡死
      return null;
    }
  }
}
