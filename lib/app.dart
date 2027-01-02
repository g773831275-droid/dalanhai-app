import 'dart:io';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/services.dart';
import 'theme/colors.dart';
import 'theme/theme.dart';
import 'pages/splash_page.dart';
import 'services/version_gate.dart';
import 'services/cloud_api.dart';
import 'data/data_store_provider.dart';
import 'widgets/bottom_nav.dart';
import 'tabs/islands_tab.dart';
import 'tabs/port_tab.dart';
import 'tabs/bazaar_tab.dart';
import 'tabs/captain_tab.dart';
import 'pages/composer_page.dart';
import 'pages/auth_page.dart';
import 'pages/search_page.dart';
import 'services/cloud_feed.dart'
    show kPortScrollTopSignal, kCloudFeedRefreshSignal, kCaptainScrollTopSignal, kCaptainRefreshSignal;
import 'services/post_deep_link.dart';
import 'data/prefs.dart';
import 'widgets/privacy_policy_content.dart';

/// 全局 Tab 切换通道（登录成功等场景跨页跳转用：appTabIndex.value = 3 → 船长）
final ValueNotifier<int> appTabIndex = ValueNotifier<int>(0);

/// 全局 Navigator key（MaterialApp 注入）——
/// 供根层 context 调 showDialog（EULA 弹窗等）时取 MaterialApp 内部的
/// context（含 Navigator/MaterialLocalizations），修复启动期
/// 「No MaterialLocalizations found」卡死问题
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

/// 大蓝海 App 根组件
/// 管理 4 Tab 切换 + 顶栏 + 背景 + 居中 + 发布动作
class GrandBlueApp extends StatefulWidget {
  const GrandBlueApp({super.key, required this.store, this.warmUp});

  final DataStore store;

  /// 主页基础初始化（网络预热）：SplashPage 等待它完成后进主页；
  /// null = 无预热（测试场景），闪屏立即放行
  final Future<void>? warmUp;

  @override
  State<GrandBlueApp> createState() => _GrandBlueAppState();
}

class _GrandBlueAppState extends State<GrandBlueApp> with WidgetsBindingObserver {
  int _tabIndex = 0; // 0=岛屿 1=港口 2=闹市 3=船长
  bool _splashDone = false; // 闪屏页放行（初始化就绪或 4s 兜底超时）
  bool _coldStartHeartbeatSent = false; // v2.9.20 冷启动心跳只发一次
  // 首启隐私同意闸门（xiaomi/vivo/华为合规，2026-12-29 上主干）：null=检查中
  // （走闪屏）、false=未同意（进同意页）、true=已同意（正常启动）。
  // 标记持久化复用 dalanhai_eula（Prefs，此前从未被写入 → 全量用户首启弹一次）
  bool? _privacyAccepted;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this); // v2.9.20 活跃心跳生命周期钩子
    appTabIndex.addListener(_onAppTabIndexChanged);
    _checkPrivacyConsent(); // 首启先读同意标记（毫秒级本地读，不阻塞闪屏）
    _checkForceUpdate(); // v2.9.13：启动远程版本检查（fail-open，命中弹不可关闭更新框）
    // v3.x 帖子深度链接：grandblue://post/<id> 冷/热启动接收（落地页唤起）
    PostDeepLinkHandler.instance.start(appNavigatorKey);
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        // 2026-12-10 闪屏改版配套：导航栏透明 + 不强制对比色（系统手势条
        // 在深色底上弱化显示），杜绝底部白色横条
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.light,
        systemNavigationBarContrastEnforced: false,
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    appTabIndex.removeListener(_onAppTabIndexChanged);
    super.dispose();
  }

  /// v2.9.20 活跃心跳：
  /// ① 冷启动 = 闪屏放行时发一次（此时 SessionStore.restore 已完成，token 就绪）
  /// ② 回前台 = 生命周期 resumed 再发一次（同日后端幂等去重，多余上报无副作用）
  /// 未登录/失败均在 sendActiveHeartbeat 内静默处理，绝不阻塞主流程。
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      CloudApi.instance.sendActiveHeartbeat();
    }
  }

  void _sendColdStartHeartbeat() {
    if (_coldStartHeartbeatSent) return;
    _coldStartHeartbeatSent = true;
    CloudApi.instance.sendActiveHeartbeat();
  }

  void _onAppTabIndexChanged() {
    debugPrint('[shell-tab] listener hit, new tabIndex=${appTabIndex.value}, _tabIndex=$_tabIndex, mounted=$mounted');
    if (mounted && appTabIndex.value != _tabIndex) {
      setState(() => _tabIndex = appTabIndex.value);
    }
  }

  /// 首启隐私同意：读本地标记（dalanhai_eula）。毫秒级本地读，不阻塞闪屏。
  Future<void> _checkPrivacyConsent() async {
    try {
      final bool accepted = await Prefs.isEulaAccepted();
      if (mounted) setState(() => _privacyAccepted = accepted);
    } catch (_) {
      // fail-open：本地存储异常放行进入 App（与 VersionGate 同口径，不卡死用户）
      if (mounted) setState(() => _privacyAccepted = true);
    }
  }

  /// 「拒绝」：弹提示停留同意页，不杀进程（2026-12-30 用户定版：iOS/Android
  /// 统一口径，避免 exit() 程序性强杀——苹果有被拒先例，安卓侧也表现更友好；
  /// xiaomi/vivo 审核包 vivo-audit-2.0.7 分支仍为 pop+exit 杀进程版，两家审核
  /// 原话要求「拒绝后退出 App」，勿混淆）。下次打开 App 未同意仍会再弹闸门。
  Future<void> _onPrivacyRefuse() async {
    final BuildContext? navCtx = appNavigatorKey.currentContext;
    if (navCtx == null) return;
    await showDialog<void>(
      context: navCtx,
      barrierDismissible: false,
      builder: (BuildContext dCtx) => AlertDialog(
        backgroundColor: AppColors.deep,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('需要同意隐私政策',
            style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w700)),
        content: const Text('不同意隐私政策将无法使用大蓝海。如需继续使用，请点击「同意」。',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx),
            child: const Text('好的', style: TextStyle(color: AppColors.gold)),
          ),
        ],
      ),
    );
  }

  /// v2.9.13：启动远程版本检查。
  /// v3.x：Android 专属硬编码强制门优先（独立于远程 version.json，
  /// iOS 恒不触发）；硬门未命中才走远程 minSupportedVersionCode 检查
  /// （主流程原样保留，version.json 维持 latest=5/min=5 时 iOS/新 Android 均放行）。
  /// VersionGate.fail-open（断网/解析失败放行）；命中弹不可关闭强制更新框
  /// （barrierDismissible=false + PopScope 拦返回键），
  /// 「立即更新」按平台分流外部打开（iOS=App Store / Android=官网下载页）。
  Future<void> _checkForceUpdate() async {
    // Android 硬编码门（ANDROID_MIN_FORCE_CODE=6）：仅 Android 参与，
    // iOS 在方法内直接返回 null，远程检查仍会继续执行（主流程不变）
    final String? hardUrl = await VersionGate.checkAndroidForceUpdate();
    if (!mounted) return;
    if (hardUrl != null) {
      _showForceUpdateDialog(hardUrl);
      return; // 硬门已命中，短路远程检查防双弹窗叠加
    }
    final String? url = await VersionGate.checkForceUpdate();
    if (!mounted || url == null) return;
    _showForceUpdateDialog(url);
  }

  /// 同步弹窗（无 async gap）：navigatorKey 的 context 与 State.mounted 无关，
  /// 不触发 use_build_context_synchronously。
  ///
  /// 复制链接兜底：更新地址行常显随时可复制（iOS=App Store 链接 /
  /// Android=官网下载页，由 VersionGate 按平台分流）；跳转失败给出
  /// 平台对应的引导文案，用户不再卡在弹窗无出路。
  ///
  /// ⚠️ 弹窗是压在 Scaffold 之上的 modal 路由，ScaffoldMessenger 的 SnackBar
  /// 画在 Scaffold 层会被 dialog 盖住（用户看不到反馈）——因此所有反馈
  /// 一律画在弹窗内部：复制 = 按钮文字「已复制 ✓」1.5s 还原；跳转失败 =
  /// content 内红色警示文字。不依赖任何 Overlay/层级。
  void _showForceUpdateDialog(String url) {
    final BuildContext? navCtx = appNavigatorKey.currentContext;
    if (navCtx == null) return;
    final bool isIOS = Platform.isIOS;
    final String launchFailMsg = isIOS
        ? '未能打开 App Store，请复制链接手动打开，或在 App Store 搜索本应用名更新'
        : '未自动打开浏览器，请复制地址手动打开';

    Future<void> doLaunch(void Function() onFail) async {
      final Uri uri = Uri.parse(url);
      debugPrint('[force-update] doLaunch tapped, url=$url');
      try {
        // 不用 canLaunchUrl 前置：Android 11+ 包可见性限制下，manifest 未声明
        // <queries> ACTION_VIEW+scheme https 时它对网页链接恒 false，会误杀主路径；
        // launchUrl 的返回值才是真实结果（失败返回 false 或抛异常）
        final bool ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
        if (ok) {
          debugPrint('[force-update] launchUrl ok');
          return;
        }
      } on Exception {
        // 跳转异常走失败兜底
      }
      debugPrint('[force-update] launch failed, show inline warn');
      onFail();
    }

    showDialog<void>(
      context: navCtx,
      barrierDismissible: false, // 点空白不消失
      builder: (BuildContext dialogCtx) {
        // 弹窗内自持状态：复制按钮文案切换 / 失败警示显隐
        bool copied = false;
        bool launchFailed = false;
        return PopScope(
          canPop: false, // Android 返回键也不放行
          child: StatefulBuilder(
            builder: (BuildContext sbCtx, StateSetter setState) => AlertDialog(
              backgroundColor: AppColors.deep,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
              title: const Text('发现新版本',
                  style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 17,
                      fontWeight: FontWeight.w700)),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('当前版本已停止支持，请更新到最新版本后继续使用大蓝海。',
                      style: TextStyle(
                          color: AppColors.textSecondary, fontSize: 13)),
                  const SizedBox(height: 12),
                  // 更新地址行常显：随时可复制，不等跳转失败才出现
                  Row(children: [
                    Expanded(
                      child: Text(url,
                          style: const TextStyle(
                              color: AppColors.sky, fontSize: 12),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis),
                    ),
                    TextButton.icon(
                      onPressed: () async {
                        debugPrint('[force-update] copy tapped');
                        if (copied) return;
                        await Clipboard.setData(ClipboardData(text: url));
                        debugPrint('[force-update] clipboard set: $url');
                        if (!sbCtx.mounted) return;
                        setState(() => copied = true);
                        // 1.5s 后还原「复制」，弹窗不可关闭期间必然可见
                        Future.delayed(const Duration(milliseconds: 1500),
                            () {
                          if (sbCtx.mounted) setState(() => copied = false);
                        });
                      },
                      style: TextButton.styleFrom(
                          foregroundColor: AppColors.sky,
                          padding: const EdgeInsets.symmetric(horizontal: 8)),
                      icon: Icon(copied ? Icons.check : Icons.copy, size: 14),
                      label: Text(copied ? '已复制 ✓' : '复制',
                          style: const TextStyle(fontSize: 12)),
                    ),
                  ]),
                  // 跳转失败兜底：内联红色警示（SnackBar 会被 dialog 盖住）
                  if (launchFailed) ...[
                    const SizedBox(height: 8),
                    Text(launchFailMsg,
                        style: const TextStyle(
                            color: Color(0xFFFF8A7A), fontSize: 12)),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => doLaunch(() {
                    if (sbCtx.mounted) setState(() => launchFailed = true);
                  }),
                  style: TextButton.styleFrom(
                      foregroundColor: AppColors.gold),
                  child: const Text('立即更新',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  final _pages = const [
    IslandsTab(),
    PortTab(),
    BazaarTab(),
    CaptainTab(),
  ];

  static const _tabTitles = ['大蓝海', '港口', '闹市', '船长'];
  static const _tabSubs = [
    'GRAND · BLUE · VOYAGE',
    'HARBOR · 与同海域的船员交换故事',
    'BAZAAR · 岛屿社群与同好酒馆',
    'CAPTAIN · 你的航海身份',
  ];

  void _onTabSelected(int i) {
    // 未登录点「船长」Tab（3）→ 不展示船长主页，直接打开「扬帆登船」登录页；
    // 登录成功后 auth_page 会设 appTabIndex.value = 3，自动落到船长 Tab
    if (i == 3 && !widget.store.isLoggedIn) {
      final BuildContext navCtx = appNavigatorKey.currentContext ?? context;
      if (!navCtx.mounted) return;
      Navigator.of(navCtx).push(MaterialPageRoute(builder: (_) => const AuthPage()));
      return;
    }

    // 双击「港口」Tab（航海志 2026-12-04 清辉提议，借鉴 X/Twitter）：
    // 已选中状态下 ≤300ms 内第二次点击 → 平滑回顶 + 重拉列表（两者并行）。
    // 判定只在导航回调层（唯一同时持有点击事件与选中态的地方）；
    // 回顶/刷新经全局信号下发，PortTab 监听自处理（页面层收不到选中态重复点击）。
    // 未选中点击 / 选中态单次点击 → 只走下方原有切换逻辑，不回顶不刷新。
    if (i == 1 && _tabIndex == 1) {
      final DateTime now = DateTime.now();
      final DateTime? last = _lastPortTapAt;
      if (last != null && now.difference(last).inMilliseconds <= 300) {
        _lastPortTapAt = null; // 消费本次双击，防三击被拆成两次双击
        kPortScrollTopSignal.value++; // PortTab 监听 → animateTo(0)（顶部/无附着静默跳过）
        kCloudFeedRefreshSignal.value++; // PortTab 既有监听 → _refreshCloud()
        return; // 已选中，无需切页
      }
      _lastPortTapAt = now;
    } else if (i == 3 && _tabIndex == 3) {
      // 双击「船长」Tab（与港口同源交互，判定层/间隔/消费语义完全一致）：
      // 回顶走 kCaptainScrollTopSignal；刷新走 kCaptainRefreshSignal
      // （CaptainTab 监听 → 与下拉 RefreshIndicator 同源的 Future.wait 拉取）
      final DateTime now = DateTime.now();
      final DateTime? last = _lastCaptainTapAt;
      if (last != null && now.difference(last).inMilliseconds <= 300) {
        _lastCaptainTapAt = null;
        kCaptainScrollTopSignal.value++;
        kCaptainRefreshSignal.value++;
        return;
      }
      _lastCaptainTapAt = now;
    } else {
      _lastPortTapAt = null; // 切走/切进其他 Tab → 作废残留判定窗口
      _lastCaptainTapAt = null;
    }

    // v2.9.3 修复：统一走 appTabIndex（单一向源）。
    // 旧实现只 setState(_tabIndex) 不写 appTabIndex → 两者脱钩：
    // 底部点过闹市后 appTabIndex 仍是旧值，composer 再设 appTabIndex=1
    // 会因"值未变"不触发通知 → 第二次发帖永远切不回港口
    appTabIndex.value = i; // _onAppTabIndexChanged 监听后统一 setState
  }

  /// 港口双击判定窗口（上一次选中态点击港口的时间戳；null = 窗口外）
  DateTime? _lastPortTapAt;

  /// 船长双击判定窗口（与港口平行，互不干扰）
  DateTime? _lastCaptainTapAt;

  Future<void> _onCompose() async {
    // 根层 State 的 context 在 MaterialApp 外部（Navigator/ScaffoldMessenger
    // 都是其后代而非祖先）→ 统一经全局 navigatorKey 取 MaterialApp 内部 context
    final BuildContext navCtx = appNavigatorKey.currentContext ?? context;
    if (!navCtx.mounted) return;

    // v2.9：未登录点发布 → 弹窗引导登录/注册，不直接进发布页
    //（EULA 勾选已前移至登录/注册流程，发帖处不再重复弹守则）
    if (!widget.store.isLoggedIn) {
      final go = await showDialog<bool>(
        context: navCtx,
        builder: (_) => AlertDialog(
          backgroundColor: AppColors.cardSolid,
          title: const Text(
            '需要登船',
            style: TextStyle(color: AppColors.gold, fontSize: 16, fontWeight: FontWeight.bold),
          ),
          content: const Text(
            '登录后即可发布航海日志，与船员们分享你的航程',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 13, height: 1.6),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(navCtx, false),
              child: const Text('取消', style: TextStyle(color: AppColors.textSecondary)),
            ),
            TextButton(
              onPressed: () => Navigator.pop(navCtx, true),
              child: const Text('去登录', style: TextStyle(color: AppColors.gold)),
            ),
          ],
        ),
      );
      if (go == true && navCtx.mounted) {
        await Navigator.of(navCtx).push(
          MaterialPageRoute(builder: (_) => const AuthPage(returnTo: 'captain')),
        );
      }
      return;
    }

    if (!navCtx.mounted) return;
    Navigator.of(navCtx).push(MaterialPageRoute(builder: (_) => const ComposerPage()));
  }

  @override
  Widget build(BuildContext context) {
    return DataStoreProvider(
      store: widget.store,
      child: MaterialApp(
        title: '大蓝海',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.dark,
        navigatorKey: appNavigatorKey, // 全局导航键（EULA 等根层弹窗的 context 来源）
        // 2026-12-10 闪屏页：初始化就绪或 4s 兜底超时后放行主页；
        // VersionGate 检查在 initState 立即启动，命中更新框直接盖在闪屏上
        // 首启同意闸门：未同意 → 全屏隐私政策同意页（拒绝弹提示停留），
        // 同意/检查中 → 原闪屏→主壳链路原样不动
        home: _privacyAccepted == false
            ? PrivacyPolicyView(
                consentMode: true,
                onAgree: () async {
                  await Prefs.acceptEula(); // 持久化标记，后续启动不再弹出
                  if (mounted) setState(() => _privacyAccepted = true);
                },
                onRefuse: _onPrivacyRefuse,
              )
            : _splashDone
            ? _buildShell()
            : SplashPage(
                initFuture: widget.warmUp ?? Future<void>.value(),
                onDone: () {
                  if (mounted) {
                    setState(() => _splashDone = true);
                    _sendColdStartHeartbeat(); // v2.9.20 冷启动活跃心跳
                  }
                },
              ),
      ),
    );
  }

  /// 主壳：顶栏 + 4 Tab + 底部导航（原 home 内容原样搬入，逻辑零改动）
  Widget _buildShell() {
    return Scaffold(
          backgroundColor: AppColors.abyss,  // 防止 IndexedStack 边缘露出 Material 黑色
          body: Stack(
            children: [
              // 背景层：径向渐变 + 水波纹
              const _AppBackground(),
              // 前景：顶栏 + 内容
              Column(
                children: [
                  // 顶栏
                  _TopBar(
                    title: _tabTitles[_tabIndex],
                    subtitle: _tabSubs[_tabIndex],
                    // 点击标题回顶（v2.0.7 航海志需求）：仅港口/船长两页接入，
                    // 复用双击底部 Tab 同一条全局信号链路（监听端自带防御）；
                    // 岛屿/闹市传 null → 标题不可点，行为不变
                    onTitleTap: _tabIndex == 1
                        ? () => kPortScrollTopSignal.value++
                        : _tabIndex == 3
                            ? () => kCaptainScrollTopSignal.value++
                            : null,
                    // 港口页差异化（搜索 v1 前置改造）：关装饰罗盘 + 右上搜索图标；
                    // 热区 = 右缘全高竖条 56dp（2027-01-02 方案 A），图标视觉位置不变
                    showCompass: _tabIndex != 1,
                    trailing: _tabIndex == 1
                        ? const Icon(Icons.search, size: 24, color: AppColors.gold)
                        : null,
                    onTrailingTap: _tabIndex == 1
                        ? () {
                            // 主壳不在 Navigator 子树内：必须走全局 navigatorKey
                            // （同 L266 未登录点船长 Tab 的 AuthPage 跳转方式）
                            final BuildContext navCtx =
                                appNavigatorKey.currentContext ?? context;
                            if (!navCtx.mounted) return;
                            Navigator.of(navCtx).push(MaterialPageRoute(
                                builder: (_) => const SearchPage()));
                          }
                        : null,
                  ),
                  // Tab 内容
                  Expanded(
                    child: IndexedStack(
                      index: _tabIndex,
                      children: _pages,
                    ),
                  ),
                ],
              ),
            ],
          ),
          extendBody: true,
          bottomNavigationBar: BottomNav(
            currentIndex: _tabIndex,
            onTabSelected: _onTabSelected,
            onCompose: _onCompose,
          ),
    );
  }
}

// ── 背景层：多层径向渐变 + 水波纹点阵 ──
// 对应 H5 body 背景 + body::before 水波纹层
class _AppBackground extends StatelessWidget {
  const _AppBackground();

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // 1. 基础线性渐变 #04101F → #061a34 → #04101F
        Container(decoration: const BoxDecoration(gradient: AppColors.bodyGradient)),
        // 2. 顶部径向光晕 #1a4c86
        Positioned(
          top: -200,
          left: -200,
          right: -200,
          height: 600,
          child: Container(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment.center,
                radius: 0.8,
                colors: [
                  AppColors.bgGlow1.withValues(alpha: 0.6),
                  Colors.transparent,
                ],
              ),
            ),
          ),
        ),
        // 3. 底部径向光晕 #0b2a52
        Positioned(
          bottom: -150,
          right: -100,
          width: 500,
          height: 400,
          child: Container(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment.center,
                radius: 0.8,
                colors: [
                  AppColors.bgGlow2.withValues(alpha: 0.5),
                  Colors.transparent,
                ],
              ),
            ),
          ),
        ),
        // 4. 水波纹点阵层（对应 body::before）
        Positioned.fill(
          child: CustomPaint(painter: _WaterTexturePainter()),
        ),
      ],
    );
  }
}

/// 水波纹点阵绘制器 — 对应 H5 body::before
/// 三组不同颜色/大小/间距的重复圆点
class _WaterTexturePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    // 第一组：蓝色点，间距 220px，半径 2px
    final paint1 = Paint()..color = AppColors.sky.withValues(alpha: 0.12);
    const step1 = 220.0;
    for (double x = step1 * 0.2; x < size.width; x += step1) {
      for (double y = step1 * 0.3; y < size.height; y += step1) {
        canvas.drawCircle(Offset(x, y), 2, paint1);
      }
    }
    // 第二组：金色点，间距 300px，半径 1.5px
    final paint2 = Paint()..color = AppColors.gold.withValues(alpha: 0.10);
    const step2 = 300.0;
    for (double x = step2 * 0.7; x < size.width; x += step2) {
      for (double y = step2 * 0.6; y < size.height; y += step2) {
        canvas.drawCircle(Offset(x, y), 1.5, paint2);
      }
    }
    // 第三组：蓝色点，间距 260px，半径 2px
    final paint3 = Paint()..color = AppColors.sky.withValues(alpha: 0.10);
    const step3 = 260.0;
    for (double x = step3 * 0.4; x < size.width; x += step3) {
      for (double y = step3 * 0.8; y < size.height; y += step3) {
        canvas.drawCircle(Offset(x, y), 2, paint3);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ── 顶栏 — 对应 H5 .topbar ──
// 金色渐变标题 + 副标题 + 罗盘 SVG 装饰 + 渐变背景
class _TopBar extends StatelessWidget {
  final String title;
  final String subtitle;

  /// 点击整条顶栏回顶（v2.0.7 标题回顶 → 2027-01-02 热区扩为全顶栏全覆盖）：
  /// 仅港口/船长两页传入（主壳按 _tabIndex 下发全局回顶信号，
  /// 监听端自带「已在顶部/无附着」静默防御）；null（岛屿/闹市）→ 不挂手势。
  /// 港口页右上搜索图标为内层手势，竞技场内层优先，不误触回顶。
  final VoidCallback? onTitleTap;

  /// 右上罗盘装饰开关（默认 true）—— 港口页传 false 下线装饰罗盘，为搜索图标让位；
  /// 其他 Tab 不传 = 现状不变
  final bool showCompass;

  /// 右侧功能位（2027-01-02 方案 A：右缘全高竖条 56dp 热区，含状态栏下方与
  /// 底部 padding）—— 港口页传搜索图标；其他 Tab 传 null = 现状不变。
  /// 罗盘为 opacity 0.10 水印层不占布局；图标经竖条内 Center 居中，
  /// 视觉位置与原 44 行居中一致
  final Widget? trailing;

  /// 右侧功能位点击回调（竖条内层手势，竞技场优先于外层回顶）；null = 不可点
  final VoidCallback? onTrailingTap;

  const _TopBar({
    required this.title,
    required this.subtitle,
    this.onTitleTap,
    this.showCompass = true,
    this.trailing,
    this.onTrailingTap,
  });

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.viewPaddingOf(context).top;
    final Widget bar = ClipRect(
      child: Stack(children: [
        Container(
      padding: EdgeInsets.fromLTRB(16, topPadding + 10, 16, 8),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppColors.abyss.withValues(alpha: 0.9),
            AppColors.abyss.withValues(alpha: 0.0),
          ],
        ),
      ),
      child: SizedBox(
        height: 44,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // 罗盘装饰（右上角，opacity 0.10）— 70x70 不溢出；
            // showCompass=false 不渲染（港口页为搜索图标让位）
            if (showCompass)
              Positioned(
                right: -20,
                top: -8,
                child: Opacity(
                  opacity: 0.10,
                  child: CustomPaint(
                    size: const Size(70, 70),
                    painter: _CompassPainter(),
                  ),
                ),
              ),
            // 标题 + 副标题：H5 默认左对齐（详情页才居中）
            // 回顶手势在外层整条顶栏（含状态栏下方 padding，对齐 iOS 点状态栏
            // 回顶惯例）；岛屿/闹市 onTitleTap=null 不挂手势，行为不变
            Positioned.fill(
              child: Align(
                alignment: Alignment.centerLeft,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 金色渐变标题（ShaderMask 实现 background-clip:text 效果）
                    ShaderMask(
                      shaderCallback: (bounds) =>
                          AppColors.titleGoldGradient.createShader(bounds),
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontFamily: 'Cinzel',
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.5,
                          color: Colors.white,
                          height: 1,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                        letterSpacing: 1,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      ),
        // 右缘功能竖条（2027-01-02 方案 A）：全高（含状态栏下方与底部 padding）
        // × 56dp 热区；图标在内容 44 行原位居中（视觉不变）；内层手势在竞技场
        // 优先于外层回顶手势 → 竖条内只触发功能，竖条外整条顶栏回顶
        if (trailing != null)
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            width: 56,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTrailingTap,
              child: Padding(
                padding: EdgeInsets.only(top: topPadding + 10, bottom: 8),
                child: Center(child: trailing!),
              ),
            ),
          ),
      ]),
    );
    // 整条顶栏点击回顶（2027-01-02 热区全覆盖）：仅港口/船长传入 onTitleTap，
    // 包含状态栏下方 padding 区域（对齐 iOS 点状态栏回顶惯例）；
    // null（岛屿/闹市）→ 原样返回不挂手势，区域不可点行为不变
    if (onTitleTap == null) return bar;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTitleTap,
      child: bar,
    );
  }
}

/// 罗盘装饰绘制器 — 对应 H5 .compass-mark SVG
/// 两个同心圆 + 中心点 + 两个十字指针
class _CompassPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.gold
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    final cx = size.width / 2;
    final cy = size.height / 2;

    // 外圆 r=46
    canvas.drawCircle(Offset(cx, cy), 46, paint);
    // 中圆 r=36
    canvas.drawCircle(Offset(cx, cy), 36, paint);
    // 中心实心圆 r=4
    final centerPaint = Paint()
      ..color = AppColors.gold
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(cx, cy), 4, centerPaint);

    // 垂直指针（上下菱形）
    final vertPath = Path();
    vertPath.moveTo(cx, cy - 44); // 上
    vertPath.lineTo(cx + 4, cy);
    vertPath.lineTo(cx, cy + 44); // 下
    vertPath.lineTo(cx - 4, cy);
    vertPath.close();
    canvas.drawPath(
      vertPath,
      Paint()..color = AppColors.gold.withValues(alpha: 0.6),
    );

    // 水平指针
    final horzPath = Path();
    horzPath.moveTo(cx - 44, cy); // 左
    horzPath.lineTo(cx, cy - 4);
    horzPath.lineTo(cx + 44, cy); // 右
    horzPath.lineTo(cx, cy + 4);
    horzPath.close();
    canvas.drawPath(
      horzPath,
      Paint()..color = AppColors.gold.withValues(alpha: 0.4),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
