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
  /// v3.x 平台隔离（2026-12-09）：仅 Android 强制升级。iOS 直接跳过强制拦截
  /// （minSupported 仍会下发，但 iOS 不消费不弹窗；软提示通道预留后续版本实现）。
  /// 风险对齐：存量 iOS 2.0.2/2.0.3 二进制内是旧全局逻辑（无此跳过分支），
  /// 远程抬 minSupported=6 时这批 iOS 仍会弹强制框——平台分支只保护装了新包的用户。
  static Future<String?> checkForceUpdate() async {
    if (Platform.isIOS) return null; // iOS：跳过强制门槛（软提示后续版本再加）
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
}
