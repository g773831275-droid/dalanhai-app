import 'dart:async';

import 'package:flutter/material.dart';

/// 闪屏页（2026-12-10 v2.0.6；同日二次改版：深海军蓝 × 帝国金漫画风）
///
/// 职责：深海军蓝纵向渐变 + 居中帝国金粗体「大蓝海」（漫画标题字：粗重、
/// 深色投影、金渐变高亮），少量金色放射线/暗点做氛围；等待核心数据就绪进主页。
/// - [initFuture]：主页基础初始化（会话档案对齐 + 打卡镜像回填），由 main.dart
///   注入；完成即跳转主页
/// - 安全兜底：最长等待 [timeout]（4s）超时强制进主页，防无限等待；
///   超时后 initFuture 仍在后台继续跑完（DataStore 变更经 ChangeNotifier
///   增量刷新 UI，不丢数据）
/// - 热启动跳过：冷启动后用户切后台再切回（resumed）→ 直接完成跳过等待；
///   主页就绪后本页已卸载，后台往返不再经过闪屏
/// - 视觉：assets/images/splash_brand.png 三端同源，与 Android windowBackground
///   / iOS LaunchScreen 三端同源；全程 edge-to-edge（原生 theme 导航栏透明 +
///   不强制对比色），渐变延伸到系统栏后面，无白屏无白条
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
    // 品牌启动图（Pillow 离线渲染：深海军蓝渐变 + 金色细边框 + 立体鎏金大字），
    // 与 Android windowBackground / iOS LaunchScreen 共用同一张源图，
    // 像素级一致；cover 铺满全屏，异常拉伸场景由宽高比兜底
    return Image.asset(
      'assets/images/splash_brand.png',
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      alignment: Alignment.center,
      excludeFromSemantics: true,
    );
  }
}

