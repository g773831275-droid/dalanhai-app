import 'package:flutter/material.dart';
import '../theme/colors.dart';
import '../data/models.dart';
import '../data/data_store_provider.dart';
import '../data/island_groups.dart';
import '../pages/island_detail_page.dart';
import '../pages/community_isle_page.dart';
import '../widgets/app_banner.dart';

/// 岛屿 Tab — v2 海图版（2026-12-20）
///
/// 顶部 Banner（后端动态配置，开服公告入口保留）+ 二维古航海图：
/// - 近海：自律四岛（插画 + 连续天数徽章 + 打卡状态），点击进既有 IslandDetailPage
/// - 中远海：兴趣/学习/形象三个群岛聚合节点，点击弹面板展开子岛
/// - 顶部：情感避坑灯塔（独立大型岛），点击直达灯塔页
/// - 右上：未建设岛屿远景占位（不可点）
/// - 地图上的「今日已/未打卡」仅显示状态，点击一律进岛内页（产品口径）
/// - 缩放 1.0~1.6 双指轻微缩放 + 横向浏览；自律四岛为写死锚点
/// - 注意：海图页无下拉刷新（InteractiveViewer 手势冲突），
///   Banner 仍保留 10 分钟 TTL 缓存 + 重进 Tab 自动刷新链路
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

    return Column(
      children: [
        // 开服公告 / Banner（后端动态配置）——高频信息不藏
        AppBanner(
          key: _bannerKey,
          totalConquered: store.totalCheckins,
          maxStreak: store.maxStreak,
        ),
        // 段落标题（定稿布局保留）
        const _SectionTitle('你的岛屿 · Your Islands'),
        Expanded(child: _ChartArea(store: store)),
      ],
    );
  }
}

// ── 段落标题 — 前后渐变线 + Cinzel 金色文字（沿用旧版语言） ──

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
        // 海图（轻微缩放 + 横向浏览；scale=1 时吸边不迷路）
        InteractiveViewer(
          minScale: 1.0,
          maxScale: 1.6,
          panEnabled: true,
          scaleEnabled: true,
          boundaryMargin: const EdgeInsets.all(28),
          child: SizedBox(
            width: double.infinity,
            height: double.infinity,
            child: Stack(
              children: [
                // 古海图底图
                Positioned.fill(
                  child: Image.asset(
                    'assets/islands/chart_base.webp',
                    fit: BoxFit.cover,
                  ),
                ),
                // 虚线航线
                Positioned.fill(
                  child: CustomPaint(painter: _RoutePainter()),
                ),
                // 未建设岛屿（远景占位，不可点）
                const Align(
                  alignment: kGhostPos,
                  child: _GhostNode(),
                ),
                // 情感避坑灯塔（独立大型岛 → 直达灯塔页）
                Align(
                  alignment: kLighthousePos,
                  child: _LighthouseNode(
                    onTap: () => _pushLighthouse(context),
                  ),
                ),
                // 三个群岛聚合节点 → 弹面板
                for (final g in kIsleGroups)
                  Align(
                    alignment: g.pos,
                    child: _ClusterNode(
                      group: g,
                      onTap: () => _showGroupSheet(context, g),
                    ),
                  ),
                // 自律四岛 → 既有岛屿详情页
                for (final island in Island.all)
                  if (kSelfIslePos[island.id] != null)
                    Align(
                      alignment: kSelfIslePos[island.id]!,
                      child: _SelfIsleNode(
                        store: store,
                        island: island,
                        onTap: () => _pushIslandDetail(context, island),
                      ),
                    ),
              ],
            ),
          ),
        ),
        // 开辟新航线（申请岛主）——参考定稿：大按钮、醒目
        Positioned(
          left: 20,
          right: 20,
          bottom: 10,
          child: _CreateButton(onTap: () => _showCreateToast(context)),
        ),
      ],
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

// ── 虚线航线（装饰层） ──────────────────────────────────

class _RoutePainter extends CustomPainter {
  // Alignment 空间的航线连线（克制装饰，不承载信息）
  static const List<List<Alignment>> _segments = [
    [Alignment(0.0, -0.42), Alignment(-0.45, -0.08)],   // 灯塔 → 兴趣
    [Alignment(0.0, -0.42), Alignment(0.48, -0.08)],    // 灯塔 → 形象
    [Alignment(-0.45, -0.10), Alignment(-0.10, 0.0)],   // 兴趣 → 学习
    [Alignment(0.10, 0.0), Alignment(0.48, -0.10)],     // 学习 → 形象
    [Alignment(-0.50, -0.06), Alignment(-0.58, 0.31)],  // 兴趣 → 清心
    [Alignment(-0.56, 0.44), Alignment(-0.38, 0.58)],   // 清心 → 戒烟
    [Alignment(-0.22, 0.62), Alignment(0.10, 0.58)],    // 戒烟 → 健身
    [Alignment(0.26, 0.58), Alignment(0.60, 0.58)],     // 健身 → 早睡
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.gold.withValues(alpha: 0.35)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;

    for (final seg in _segments) {
      final a = Offset((seg[0].x + 1) / 2 * size.width, (seg[0].y + 1) / 2 * size.height);
      final b = Offset((seg[1].x + 1) / 2 * size.width, (seg[1].y + 1) / 2 * size.height);
      _drawDashed(canvas, a, b, paint);
    }
  }

  void _drawDashed(Canvas canvas, Offset a, Offset b, Paint paint) {
    final dir = (b - a);
    final len = dir.distance;
    if (len < 12) return;
    final unit = dir / len;
    const dashLen = 5.0;
    const gapLen = 5.0;
    double t = 0;
    while (t < len) {
      final end = (t + dashLen).clamp(0.0, len);
      canvas.drawLine(a + unit * t, a + unit * end, paint);
      t = end + gapLen;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ── 自律四岛节点 ────────────────────────────────────────

class _SelfIsleNode extends StatelessWidget {
  final dynamic store;
  final Island island;
  final VoidCallback onTap;

  const _SelfIsleNode({required this.store, required this.island, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final streak = store.streakOf(island.id);
    final done = store.isCheckedToday(island.id);
    final total = store.totalDaysOf(island.id);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 插画 + 连续天数徽章
            Stack(
              clipBehavior: Clip.none,
              children: [
                Image.asset(kSelfIsleAsset[island.id]!, width: 82),
                Positioned(
                  right: -8,
                  top: -2,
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
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: Color(0xFFF4FAFF), letterSpacing: 0.5)),
                const SizedBox(width: 4),
                Text(island.en,
                    style: const TextStyle(fontFamily: 'Cinzel', fontSize: 8, color: AppColors.copper, letterSpacing: 1.5)),
              ],
            ),
            const SizedBox(height: 1),
            // 岛训
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 110),
              child: Text(
                '"${island.slogan}"',
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 9.5, color: AppColors.textSecondary.withValues(alpha: 0.8)),
              ),
            ),
            const SizedBox(height: 1),
            // 状态行（合并显示，参考定稿：今日已打卡 · 累计 27 天）
            Text(
              done ? '今日已打卡 · 累计 $total 天' : '今日未打卡 · 累计 $total 天',
              style: TextStyle(
                fontSize: 9,
                fontWeight: done ? FontWeight.w700 : FontWeight.w500,
                color: done ? AppColors.goldLight : AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 5),
            // 打卡入口胶囊（点击进岛内页）
            _StatusChip(done: done),
          ],
        ),
      ),
    );
  }
}

/// 连续天数金色圆徽（23d 风格）
class _StreakBadge extends StatelessWidget {
  final int streak;
  const _StreakBadge({required this.streak});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.abyss.withValues(alpha: 0.88),
        border: Border.all(color: AppColors.gold, width: 1.4),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.4), blurRadius: 8)],
      ),
      alignment: Alignment.center,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: '$streak', style: const TextStyle(fontFamily: 'Cinzel', fontSize: 10.5, fontWeight: FontWeight.w800, color: AppColors.gold)),
            const TextSpan(text: 'd', style: TextStyle(fontFamily: 'Cinzel', fontSize: 7, color: AppColors.gold)),
          ],
        ),
      ),
    );
  }
}

/// 今日打卡状态胶囊（参考定稿：金色描边小胶囊，点击进岛内页）
class _StatusChip extends StatelessWidget {
  final bool done;
  const _StatusChip({required this.done});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: done ? AppColors.gold.withValues(alpha: 0.85) : AppColors.subDark.withValues(alpha: 0.9),
        ),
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
              color: done ? AppColors.gold : AppColors.subDark,
              boxShadow: done ? [BoxShadow(color: AppColors.gold.withValues(alpha: 0.8), blurRadius: 6)] : null,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            done ? '今日打卡' : '今日打卡',
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: done ? AppColors.goldLight : AppColors.textSecondary,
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
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(group.asset, width: 78),
            const SizedBox(height: 3),
            Text(group.name,
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFFF4FAFF), letterSpacing: 1)),
          ],
        ),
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
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset('assets/islands/lighthouse.webp', width: 74),
            const SizedBox(height: 3),
            const Text('情感避坑灯塔',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFFF4FAFF), letterSpacing: 1)),
            const Text('独立航区 · 清醒成长',
                style: TextStyle(fontSize: 8.5, color: AppColors.textHint)),
          ],
        ),
      ),
    );
  }
}

// ── 未建设岛屿（远景占位，不可点） ──────────────────────

class _GhostNode extends StatelessWidget {
  const _GhostNode();

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: 0.55,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset('assets/islands/ghost_island.webp', width: 48),
            const SizedBox(height: 3),
            const Text('未建设岛屿',
                style: TextStyle(fontSize: 9.5, color: AppColors.textHint)),
          ],
        ),
      ),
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
          // 拖拽指示条
          Container(
            width: 36,
            height: 4,
            margin: const EdgeInsets.only(top: 10),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(2), color: Colors.white.withValues(alpha: 0.2)),
          ),
          // 头部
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
          // 子岛列表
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
            // emoji 圆标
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
          color: AppColors.abyss.withValues(alpha: 0.78),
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
