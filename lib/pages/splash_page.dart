import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/colors.dart';

/// 闪屏页（2026-12-10 v2.0.6 新增；同日改版：深海渐变底 + 金色大字）
///
/// 职责：纵向深海三色渐变 + 居中金色粗体「大蓝海」，等待核心数据就绪再进主页。
/// - [initFuture]：主页基础初始化（会话档案对齐 + 打卡镜像回填），由 main.dart
///   注入；完成即跳转主页
/// - 安全兜底：最长等待 [timeout]（4s）超时强制进主页，防无限等待；
///   超时后 initFuture 仍在后台继续跑完（DataStore 变更经 ChangeNotifier
///   增量刷新 UI，不丢数据）
/// - 热启动跳过：冷启动后用户切后台再切回（resumed）→ 直接完成跳过等待；
///   主页就绪后本页已卸载，后台往返不再经过闪屏
/// - 视觉：LinearGradient 顶 #04101F / 中 #072A44 / 底 #0A3D62，与 Android
///   windowBackground（launch_gradient shape）/ iOS LaunchScreen（SplashGradient
///   铺满图）三端同源，全程无白屏；文字统一由 Flutter 渲染保证双端一致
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
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            Color(0xFF04101F), // 顶：abyss
            Color(0xFF072A44), // 中
            Color(0xFF0A3D62), // 底
          ],
          stops: <double>[0.0, 0.5, 1.0],
        ),
      ),
      child: const Center(
        child: Text(
          '大蓝海',
          style: TextStyle(
            fontSize: 52,
            fontWeight: FontWeight.w800,
            color: AppColors.gold,
            letterSpacing: 6,
            decoration: TextDecoration.none,
          ),
        ),
      ),
    );
  }
}
