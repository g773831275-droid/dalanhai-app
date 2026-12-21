import 'dart:math' show min, pi;

import 'package:flutter/material.dart';
import '../theme/colors.dart';
import '../data/models.dart';
import '../data/data_store_provider.dart';
import '../data/island_groups.dart';
import '../pages/island_detail_page.dart';
import '../pages/community_isle_page.dart';
import '../widgets/app_banner.dart';

/// 岛屿 Tab — v2 海图版（2026-12-20 定稿改造）
///
/// 结构（自上而下，Column 固定分区）：
/// - Banner（后端动态配置，开服公告入口）
/// - 「你的岛屿 · YOUR ISLANDS」段落标题
/// - 海图区 Expanded：
///     · 底图 = 代码绘制静态层（深海渐变+经纬网+罗盘+暗角，不参与缩放平移）
///     · 节点层 = 固定设计画布 393x432（岛屿页新版定稿坐标，FittedBox scaleDown
///       适配——大屏 1:1、小屏等比缩小，布局所见即所得）
///     · 节点：灯塔/未建设(右上·置灰)/三群岛聚合(弹面板)/自律四岛(进详情页)
///     · 虚线航线弱化 gold@0.22
/// - 「＋ 开辟新航线（申请岛主）」固定槽位（Column 末位，任何节点不可能遮挡）
/// - 底部导航（app shell）
///
/// 手势：节点层无手势容器（2026-12-20 实现修复）——不允许拖动/缩放，画布完整可见；
/// 岛屿/群岛仅点按（进详情/弹面板），页面无自由滚动。
/// 无下拉刷新（手势冲突），Banner 保留 TTL 缓存 + 重进 Tab 刷新链路。
class IslandsTab extends StatefulWidget {
  const IslandsTab({super.key});

  @override
  State<IslandsTab> createState() => _IslandsTabState();
}

class _IslandsTabState extends State<IslandsTab> {
  final GlobalKey<AppBannerState> _bannerKey = GlobalKey<AppBannerState>();

  @override
  Widget build(BuildContext context) {
    final store = DataStoreProvider.of(context);
    // 2026-12-21 贴底栏修复（v2.0.7）：extendBody:true 下 Scaffold 给 body 的
    // padding.bottom = 底栏实高（含 viewPadding.bottom，见 test/bottom_bar_geometry_test.dart
    // 四档 inset 实测）→ 底栏实高 + 18dp 让「申请按钮底边→底栏顶边」全机型恒 18dp，
    // 不再写死 112（旧值假设 inset≤18，iPhone17PM(inset34) 重叠 16dp / 三键导航(48) 重叠 30dp）
    final double bottomBarHeight = MediaQuery.paddingOf(context).bottom;

    return Column(
      children: [
        AppBanner(
          key: _bannerKey,
          totalConquered: store.totalCheckins,
          maxStreak: store.maxStreak,
        ),
        const _SectionTitle('你的岛屿 · Your Islands'),
        Expanded(child: _ChartArea(store: store)),
        // 开辟新航线（申请岛主）——Column 固定槽位，与海图区结构隔离，永不被遮挡
        // shell 为 extendBody:true → body 底部 padding 已含底栏实高 + 安全区（单次叠加）
        // 槽区连续背景（A+ 衔接修正）：起点咬住海图底缘 #0F2C50 → 终点 #0C2440（导航毛玻璃透出），
        // 全程单调缓降无硬线，不落回 shell #040F1D
        Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF0F2C50), Color(0xFF0C2440)],
            ),
          ),
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, bottomBarHeight + 18),
            child: _CreateButton(onTap: () => _showCreateToast(context)),
          ),
        ),
      ],
    );
  }

  void _showCreateToast(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.cardSolid,
        title: const Text('开辟新航线',
            style: TextStyle(color: AppColors.goldBright, fontSize: 18, fontWeight: FontWeight.w800)),
        content: const Text('自定义岛屿功能即将上线，关注后续版本',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('好的', style: TextStyle(color: AppColors.gold)),
          ),
        ],
      ),
    );
  }
}

// ── 段落标题 — 前后渐变线 + Cinzel 金色文字 ──────────────

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 6),
      child: Row(
        children: [
          Expanded(child: Container(
            height: 1,
            decoration: const BoxDecoration(
              gradient: LinearGradient(colors: [Colors.transparent, AppColors.goldHalf]),
            ),
          )),
          const SizedBox(width: 10),
          Text(
            text.toUpperCase(),
            style: const TextStyle(
              fontFamily: 'Cinzel',
              fontSize: 12,
              letterSpacing: 3,
              color: AppColors.gold,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: Container(
            height: 1,
            decoration: const BoxDecoration(
              gradient: LinearGradient(colors: [AppColors.goldHalf, Colors.transparent]),
            ),
          )),
        ],
      ),
    );
  }
}

// ── 海图区 ─────────────────────────────────────────────

class _ChartArea extends StatelessWidget {
  final dynamic store; // DataStore
  const _ChartArea({required this.store});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // 代码绘制底图（静态层：深海渐变+经纬网+罗盘+暗角，不跟手）
        const Positioned.fill(child: CustomPaint(painter: _ChartBasePainter())),
        // 节点层：固定设计画布，等比适配
        // 无手势容器（实现 Bug 修复 2026-12-20）：画布完整可见无需拖动/缩放，
        // 移除 InteractiveViewer 根除「整组岛屿可拖动且 offset 残留」
        Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox(
              width: kChartDesignSize.width,
              height: kChartDesignSize.height,
              child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // 左上大陆装饰（极淡 0.20，烘焙雾化朝右下淡出；底色之上、航线之下）
                    Positioned(
                      left: -6,
                      top: -4,
                      width: 145,
                      child: Opacity(
                        opacity: 0.20,
                        child: Image.asset('assets/islands/land_tl.webp'),
                      ),
                    ),
                    // 虚线航线（弱化装饰）
                    Positioned.fill(child: CustomPaint(painter: _RoutePainter())),
                    // 未建设岛屿（远景占位，不可点）
                    _placedRect(kGhostLayout, 100, const _GhostNode()),
                    // 情感避坑灯塔 → 灯塔页
                    _placedRect(kLighthouseLayout, 110, _LighthouseNode(
                      onTap: () => _pushLighthouse(context),
                    )),
                    // 三群岛聚合 → 弹面板
                    for (final g in kIsleGroups)
                      _placedRect(
                        kClusterLayout[g.id]!,
                        112,
                        _ClusterNode(group: g, onTap: () => _showGroupSheet(context, g)),
                      ),
                    // 自律四岛 → 既有详情页
                    for (final island in Island.all)
                      _placedRect(
                        kSelfIsleLayout[island.id]!,
                        island.id == 'jieyan' ? 140 : 124, // 戒烟岛列加宽：岛训单行
                        _SelfIsleNode(store: store, island: island, onTap: () => _pushIslandDetail(context, island)),
                      ),
                  ],
                ),
            ),
          ),
        ),
      ],
    );
  }

  // SVG v2 布局落位：dx = 节点中心 x，dy = 插画顶 y
  Positioned _placedRect(Offset layout, double nodeW, Widget child) {
    return Positioned(
      left: layout.dx - nodeW / 2,
      top: layout.dy,
      width: nodeW,
      child: child,
    );
  }

  void _pushLighthouse(BuildContext context) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => const CommunityIslePage.lighthouse(),
    ));
  }

  void _pushIslandDetail(BuildContext context, Island island) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => IslandDetailPage(island: island),
    ));
  }

  void _showGroupSheet(BuildContext context, IsleGroup group) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _GroupSheet(group: group),
    );
  }
}

// ── 代码绘制底图（静态：深海渐变 + 经纬网 + 罗盘 + 暗角） ─

/// 海图设计变换（2026-12-21 方案 B，v2.0.7）：
/// 与 :154 FittedBox(BoxFit.scaleDown) 完全相同的确定性公式——
/// s = min(1, boxW/393, boxH/441)，居中偏移 ox/oy。
/// _ChartBasePainter 的结构装饰（经纬网/同心圆）用同一变换锁 393×441 画布系，
/// 与节点/航线/大陆共用坐标基准；单测 chart_geometry_probe_test 断言两处一致。
({double s, Offset offset}) chartDesignTransform(Size box) {
  const Size design = Size(393, 441);
  final double s = min(1.0, min(box.width / design.width, box.height / design.height));
  return (
    s: s,
    offset: Offset((box.width - design.width * s) / 2, (box.height - design.height * s) / 2),
  );
}

class _ChartBasePainter extends CustomPainter {
  const _ChartBasePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final ({double s, Offset offset}) t = chartDesignTransform(size);
    final double s = t.s;
    final double ox = t.offset.dx;
    final double oy = t.offset.dy;

    // 1 基底：方案 B 提亮（顶部衔接公告栏暗底 → 中部纯蓝 #0F3057 → 底部微暗保持蓝相）
    canvas.drawRect(rect, Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: const [
          Color(0xFF071E38), // 顶部过渡（衔接公告栏暗底）
          Color(0xFF0F3057), // 主海面（纯蓝，亮度 +40%，对齐参考 #123049）
          Color(0xFF0F2C50), // 底部（A+ 折中末色：与槽区连续层起点同值，无接缝）
        ],
        stops: const [0.0, 0.5, 1.0],
      ).createShader(rect));

    // 2 H5 双径向柔光（bgGlow1/bgGlow2 同源，弱化）
    canvas.drawRect(rect, Paint()
      ..shader = RadialGradient(
        center: const Alignment(0, -0.15),
        radius: 0.8,
        colors: [AppColors.bgGlow1.withValues(alpha: 0.10), Colors.transparent],
      ).createShader(rect));
    canvas.drawRect(rect, Paint()
      ..shader = RadialGradient(
        center: const Alignment(0, 0.75),
        radius: 0.7,
        colors: [AppColors.bgGlow2.withValues(alpha: 0.12), Colors.transparent],
      ).createShader(rect));

    // 3 极弱暖金过渡（copper 低对比，衔接公告栏暖金氛围；非棕黄非高饱和）
    canvas.drawRect(rect, Paint()
      ..shader = RadialGradient(
        center: const Alignment(0, -0.30),
        radius: 0.55,
        colors: [AppColors.copper.withValues(alpha: 0.05), Colors.transparent],
      ).createShader(rect));
    // 局部暗金光斑（自律近海区，保留）
    canvas.drawRect(rect, Paint()
      ..shader = RadialGradient(
        center: const Alignment(0, 0.55),
        radius: 0.5,
        colors: [AppColors.gold.withValues(alpha: 0.035), Colors.transparent],
      ).createShader(rect));

    // 4 大陆剪影 ×2（暖化海军蓝地块，暗金海岸描边）
    final landFill = Paint()..color = const Color(0xFF1A3A5C).withValues(alpha: 0.16);
    final landEdge = Paint()
      ..color = const Color(0xFF8B794A).withValues(alpha: 0.12)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final landTR = Path()
      ..moveTo(size.width * 0.70, size.height * 0.02)
      ..quadraticBezierTo(size.width * 0.92, size.height * 0.04, size.width * 0.995, size.height * 0.15)
      ..quadraticBezierTo(size.width * 0.96, size.height * 0.21, size.width * 0.87, size.height * 0.19)
      ..quadraticBezierTo(size.width * 0.77, size.height * 0.17, size.width * 0.70, size.height * 0.09)
      ..close();
    // landTR/landBL 大陆剪影已删除（2026-12-21 用户定稿：0.16 透明度只产生干扰浅形状，不承担图2大陆体量语义）
    final landBL = Path()
      ..moveTo(0, size.height * 0.88)
      ..quadraticBezierTo(size.width * 0.10, size.height * 0.90, size.width * 0.20, size.height * 0.97)
      ..quadraticBezierTo(size.width * 0.12, size.height * 0.998, 0, size.height * 0.998)
      ..close();
    // （landBL 同上，已删除）

    // 5 经纬网（改暖金极低对比，向图2 靠拢）+ 古海图同心大圆环两道
    // 2026-12-21 方案 B：网格相位锁画布原点（x≡ox mod 52s），向 box 全域延展覆盖；
    // 密度 52s、透明度/线宽不变。同心圆圆心锁画布 (196.5,202.9)、半径 0.46×393s/0.34×393s，
    // 与灯塔锚点（dx=196.5）保持同轴——跨机型对位一致（修复前锚 box 原点/0.46h/0.46w 随 box 漂移）。
    final grid = Paint()
      ..color = AppColors.gold.withValues(alpha: 0.032)
      ..strokeWidth = 1;
    final double gridStep = 52.0 * s;
    for (double x = ox % gridStep; x < size.width; x += gridStep) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (double y = oy % gridStep; y < size.height; y += gridStep) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    final ring = Paint()
      ..color = AppColors.gold.withValues(alpha: 0.045)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final Offset ringCenter = Offset(ox + 196.5 * s, oy + 202.9 * s);
    canvas.drawCircle(ringCenter, 180.8 * s, ring);
    canvas.drawCircle(ringCenter, 133.6 * s,
        ring..color = AppColors.gold.withValues(alpha: 0.035));

    // 6 暗海岸带：四周内阴影 + 右上/左下海岸弧（暗金描边，低对比）
    final topShade = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment(0, 0.10),
        colors: [Colors.black.withValues(alpha: 0.12), Colors.transparent],
      ).createShader(rect);
    canvas.drawRect(rect, topShade);
    // bottomShade 已归零（A+ 衔接修正）：海图底缘不再被压暗，与槽区连续层无缝

    final coastBand = Paint()
      ..color = Colors.black.withValues(alpha: 0.08)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 18;
    final coastLine = Paint()
      ..color = const Color(0xFF8B794A).withValues(alpha: 0.16)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    // 右上角海岸弧（2026-12-21 方案 B：锚 box 角不变防角落缺口，半径锁设计值×s
    // 修复前 r=0.52/0.44×boxW 随机宽漂移——iPhone 228.8 vs Pixel7 213.9 观感断裂）
    final trOuter = Rect.fromCircle(center: Offset(size.width, 0), radius: 204.3 * s);
    canvas.drawArc(trOuter, pi / 2, pi / 2, false, coastBand);
    canvas.drawArc(Rect.fromCircle(center: Offset(size.width, 0), radius: 204.3 * s + 13),
        pi / 2, pi / 2, false, coastLine);
    // 左下角海岸弧
    final blOuter = Rect.fromCircle(center: Offset(0, size.height), radius: 172.9 * s);
    canvas.drawArc(blOuter, -pi / 2, pi / 2, false, coastBand);
    canvas.drawArc(Rect.fromCircle(center: Offset(0, size.height), radius: 172.9 * s + 13),
        -pi / 2, pi / 2, false, coastLine);

    // 7 边缘暗角（A+ 衔接修正：0.18 → 0.10 起步，避免底缘被压出亮暗台阶）
    canvas.drawRect(rect, Paint()
      ..shader = RadialGradient(
        radius: 1.15,
        colors: [Colors.transparent, Colors.black.withValues(alpha: 0.10)],
        stops: const [0.66, 1.0],
      ).createShader(rect));
  }

  // 罗盘按定稿要求完全不画

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ── 虚线航线（设计画布坐标系，弱化装饰） ─────────────────

class _RoutePainter extends CustomPainter {
  // 低透明度金色二次贝塞尔虚线（图 2 方向）：[起, 控, 终]（设计画布坐标）
  static const List<List<Offset>> _curves = [
    [Offset(196.5, 73.5), Offset(116.7, 105.6), Offset(67.1, 161.7)],   // 灯塔 → 兴趣
    [Offset(196.5, 73.5), Offset(276.3, 105.6), Offset(325.9, 161.7)],  // 灯塔 → 形象
    [Offset(67.1, 161.7), Offset(131.8, 165.9), Offset(196.5, 199.5)],  // 兴趣 → 学习
    [Offset(196.5, 199.5), Offset(261.2, 165.9), Offset(325.9, 161.7)], // 学习 → 形象
    [Offset(67.1, 161.7), Offset(44.0, 224.0), Offset(52.0, 282.3)],    // 兴趣 → 清心
    [Offset(52.0, 282.3), Offset(100.1, 314.8), Offset(148.2, 318.3)],  // 清心 → 戒烟
    [Offset(148.2, 318.3), Offset(196.3, 315.8), Offset(244.4, 282.3)], // 戒烟 → 健身
    [Offset(244.4, 282.3), Offset(292.5, 311.8), Offset(330.0, 315.1)], // 健身 → 早睡
    [Offset(325.9, 161.7), Offset(348.0, 237.0), Offset(340.6, 315.1)], // 形象 → 早睡（凸右 14.7dp，穿形象岛名文字后方）
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.gold.withValues(alpha: 0.30)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;

    for (final c in _curves) {
      final path = Path()
        ..moveTo(c[0].dx, c[0].dy)
        ..quadraticBezierTo(c[1].dx, c[1].dy, c[2].dx, c[2].dy);
      // 沿贝塞尔 metric 分段提取虚线（dash 6 / gap 8）
      final metric = path.computeMetrics().first;
      double dist = 0;
      while (dist < metric.length) {
        final end = (dist + 6.0).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(dist, end), paint);
        dist = end + 8.0;
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ── 自律四岛节点（插画 + 角标 + 岛名/英文/累计天数/状态胶囊） ──

class _SelfIsleNode extends StatelessWidget {
  final dynamic store;
  final Island island;
  final VoidCallback onTap;

  const _SelfIsleNode({required this.store, required this.island, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final streak = store.streakOf(island.id);
    final state = store.todayStateOf(island.id); // 真源：服务端 todayChecked（Asia/Shanghai）
    final total = store.totalDaysOf(island.id);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 插画 + 连续天数徽章
          Stack(
            clipBehavior: Clip.none,
            children: [
              Image.asset(kSelfIsleAsset[island.id]!, width: kSelfIsleWidth[island.id]!),
              Positioned(
                right: -10,
                top: -4,
                child: _StreakBadge(streak: streak),
              ),
            ],
          ),
          const SizedBox(height: 3),
          // 岛名 + 英文
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(island.name,
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFFF2EFE5), letterSpacing: 0.5)),
              const SizedBox(width: 4),
              Text(island.en,
                  style: const TextStyle(fontFamily: 'Cinzel', fontSize: 8, color: AppColors.copper, letterSpacing: 1.5)),
            ],
          ),
          const SizedBox(height: 2),
          // 累计天数（纯统计口径：不随今日打卡状态变色，不表达今日状态）
          Text(
            '累计 $total 天',
            style: const TextStyle(
              fontSize: 8.5,
              fontWeight: FontWeight.w500,
              color: Color(0xFF9FB0C8),
            ),
          ),
          const SizedBox(height: 4),
          // 今日状态胶囊（点击进岛内页；已打卡不触发重复打卡）
          _StatusChip(state: state),
        ],
      ),
    );
  }
}

/// 连续天数金色圆徽（22d / 3d / 0d）
class _StreakBadge extends StatelessWidget {
  final int streak;
  const _StreakBadge({required this.streak});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.abyss.withValues(alpha: 0.88),
        border: Border.all(color: AppColors.gold, width: 1.3),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.4), blurRadius: 8)],
      ),
      alignment: Alignment.center,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: '$streak', style: const TextStyle(fontFamily: 'Cinzel', fontSize: 9.5, fontWeight: FontWeight.w800, color: AppColors.gold)),
            const TextSpan(text: 'd', style: TextStyle(fontFamily: 'Cinzel', fontSize: 6.5, color: AppColors.gold)),
          ],
        ),
      ),
    );
  }
}

/// 今日打卡状态胶囊（状态驱动：已打卡金色弱化 / 未打卡灰蓝 / 获取中 / 同步失败）
class _StatusChip extends StatelessWidget {
  final TodayCheckState state;
  const _StatusChip({required this.state});

  @override
  Widget build(BuildContext context) {
    final checked = state == TodayCheckState.checked;
    final (label, dotColor, textColor, borderColor) = switch (state) {
      TodayCheckState.checked => (
          '今日已打卡', AppColors.gold, const Color(0xFFF2D488), AppColors.gold.withValues(alpha: 0.85)),
      TodayCheckState.unchecked => (
          '今日未打卡', AppColors.subDark, const Color(0xFF9FB0C8), AppColors.subDark.withValues(alpha: 0.9)),
      TodayCheckState.loading => (
          '获取中…', AppColors.textHint, AppColors.textHint, AppColors.textHint.withValues(alpha: 0.6)),
      _ => (
          '状态同步失败', AppColors.coral, const Color(0xFFE45B3A), AppColors.coral.withValues(alpha: 0.55)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: borderColor),
        color: AppColors.abyss.withValues(alpha: 0.55),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: dotColor,
              boxShadow: checked ? [BoxShadow(color: AppColors.gold.withValues(alpha: 0.8), blurRadius: 6)] : null,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 8.5,
              fontWeight: checked ? FontWeight.w700 : FontWeight.w500,
              color: textColor,
            ),
          ),
        ],
      ),
    );
  }
}

// ── 群岛聚合节点 ────────────────────────────────────────

class _ClusterNode extends StatelessWidget {
  final IsleGroup group;
  final VoidCallback onTap;

  const _ClusterNode({required this.group, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset(group.asset, width: kClusterWidth[group.id]!),
          const SizedBox(height: 3),
          Text(group.name,
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFFF2EFE5), letterSpacing: 0.5)),
        ],
      ),
    );
  }
}

// ── 灯塔节点 ────────────────────────────────────────────

class _LighthouseNode extends StatelessWidget {
  final VoidCallback onTap;
  const _LighthouseNode({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset('assets/islands/lighthouse.webp', width: 89.3),
          const SizedBox(height: 3),
          const Text('情感避坑灯塔',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFFF2EFE5), letterSpacing: 0.5)),
        ],
      ),
    );
  }
}

// ── 未建设岛屿（远景占位，不可点） ──────────────────────

class _GhostNode extends StatelessWidget {
  const _GhostNode();

  @override
  Widget build(BuildContext context) {
    // 可读性修正：仅插画保留置灰弱化（不可伪装成可用入口），文字脱离整节点暗化，
    // 提亮到累计天数同色系 #9FB0C8（早睡岛「累计 xx 天」代码核对口径）
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Opacity(
          opacity: 0.45,
          child: Image.asset('assets/islands/ghost_island.webp', width: 67.4),
        ),
        const SizedBox(height: 3),
        const Text('未建设岛屿',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF9FB0C8))),
        const SizedBox(height: 2),
        Text('远景·尚未开放',
            style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w500,
                color: const Color(0xFF9FB0C8).withValues(alpha: 0.9))),
      ],
    );
  }
}

// ── 群岛面板（弹层展开子岛） ────────────────────────────

class _GroupSheet extends StatelessWidget {
  final IsleGroup group;
  const _GroupSheet({required this.group});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.72),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment(-0.5, -0.5),
          end: Alignment(0.5, 0.5),
          colors: [Color(0xBF123A6B), Color(0xD90A1F3D)],
        ),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.35)),
        boxShadow: AppColors.cardShadow,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 36,
            height: 4,
            margin: const EdgeInsets.only(top: 10),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(2), color: Colors.white.withValues(alpha: 0.2)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.asset(group.asset, width: 58),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(group.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFFF4FAFF))),
                          const SizedBox(width: 6),
                          Text(group.en, style: const TextStyle(fontFamily: 'Cinzel', fontSize: 9, color: AppColors.copper, letterSpacing: 2)),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(group.coreFunc, style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: AppColors.gold.withValues(alpha: 0.18)),
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
              itemCount: group.isles.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final isle = group.isles[i];
                return _SubIsleRow(
                  isle: isle,
                  onTap: () {
                    Navigator.of(context).pop(); // 先收面板再进页
                    Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => CommunityIslePage(groupName: group.name, isle: isle),
                    ));
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _SubIsleRow extends StatelessWidget {
  final SubIsle isle;
  final VoidCallback onTap;

  const _SubIsleRow({required this.isle, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: Colors.white.withValues(alpha: 0.05),
          border: Border.all(color: AppColors.cardBorder),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(13),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF185FA5), Color(0xFF0A2F5C)],
                ),
                border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
              ),
              alignment: Alignment.center,
              child: Text(isle.emoji, style: const TextStyle(fontSize: 20)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(isle.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFFF4FAFF))),
                      const SizedBox(width: 5),
                      Text(isle.en, style: const TextStyle(fontFamily: 'Cinzel', fontSize: 8.5, color: AppColors.copper, letterSpacing: 1.5)),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${isle.intro}｜${isle.topics.join(' · ')}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 10.5, color: AppColors.textSecondary, height: 1.4),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Text('›', style: TextStyle(fontSize: 18, color: AppColors.gold)),
          ],
        ),
      ),
    );
  }
}

// ── 开辟新航线按钮 ──────────────────────────────────────

class _CreateButton extends StatelessWidget {
  final VoidCallback onTap;
  const _CreateButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          // A+ 衔接修正：abyss@0.78 → @0.15 极淡填充，消除暗色贴片；描边/文字/热区/点击逻辑不动
          color: AppColors.abyss.withValues(alpha: 0.15),
          border: Border.all(color: AppColors.gold.withValues(alpha: 0.55), width: 1.5),
          boxShadow: AppColors.cardShadow,
        ),
        alignment: Alignment.center,
        child: const Text(
          '＋ 开辟新航线（申请岛主）',
          style: TextStyle(
            fontFamily: 'Cinzel',
            fontSize: 14,
            color: AppColors.gold,
            letterSpacing: 2,
          ),
        ),
      ),
    );
  }
}
