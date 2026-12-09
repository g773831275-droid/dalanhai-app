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
/// - 视觉：LinearGradient 顶 #0B1F3A / 底 #071528，与 Android windowBackground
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
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Color(0xFF0B1F3A), Color(0xFF071528)],
        ),
      ),
      child: const Center(
        child: _BrandTitle(),
      ),
    );
  }
}

/// 品牌标题：双层文字——底层暗蓝黑厚投影，顶层帝国金渐变（顶亮 #F4D27A →
/// 底 #D4AF37），粗重漫画标题感；显式 TextDecoration.none 阻断继承残留
class _BrandTitle extends StatelessWidget {
  const _BrandTitle();

  static const TextStyle _base = TextStyle(
    fontSize: 56,
    fontWeight: FontWeight.w900,
    letterSpacing: 8,
    height: 1.1,
    decoration: TextDecoration.none,
  );

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        // 深色投影层（暗蓝黑 #050D1A）
        Text(
          '大蓝海',
          textAlign: TextAlign.center,
          style: _base.copyWith(
            color: const Color(0xFF050D1A),
            shadows: const [
              Shadow(color: Color(0xFF050D1A), blurRadius: 18, offset: Offset(0, 6)),
            ],
          ),
        ),
        // 鎏金渐变前景层
        ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (Rect bounds) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[Color(0xFFF4D27A), Color(0xFFD4AF37)],
          ).createShader(bounds),
          child: const Text('大蓝海', style: _base),
        ),
      ],
    );
  }
}
