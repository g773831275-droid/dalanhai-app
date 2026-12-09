import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/colors.dart';

/// 闪屏页（2026-12-10 v2.0.6 新增）
///
/// 职责：品牌 Logo + 加载转圈，等待核心数据就绪再进主页。
/// - [initFuture]：主页基础初始化（会话档案对齐 + 打卡镜像回填），由 main.dart
///   注入；完成即跳转主页
/// - 安全兜底：最长等待 [timeout]（4s）超时强制进主页，防无限等待；
///   超时后 initFuture 仍在后台继续跑完（DataStore 变更经 ChangeNotifier
///   增量刷新 UI，不丢数据）
/// - 热启动跳过：冷启动后用户切后台再切回（resumed）→ 直接完成跳过等待；
///   主页就绪后本页已卸载，后台往返不再经过闪屏
/// - 视觉：背景 #04101F 与 Android windowBackground / iOS LaunchScreen
///   静态底图一致，冷启动全程无白屏
class SplashPage extends StatefulWidget {
  const SplashPage({
    super.key,
    required this.initFuture,
    required this.onDone,
    this.timeout = const Duration(seconds: 4),
  });

  final Future<void> initFuture;
  final VoidCallback onDone;
  final Duration timeout;

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> with WidgetsBindingObserver {
  bool _done = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer(widget.timeout, _finish);
    widget.initFuture.whenComplete(_finish);
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// 后台切回（resumed）→ 跳过剩余等待直接进主页（initFuture 后台继续）
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _finish();
  }

  void _finish() {
    if (!mounted || _done) return;
    _done = true;
    _timer?.cancel();
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.abyss,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Logo：与启动图标同源（assets/images/icon.png）
            ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: Image.asset(
                'assets/images/icon.png',
                width: 120,
                height: 120,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(height: 36),
            const SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(
                color: AppColors.gold,
                strokeWidth: 2.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
