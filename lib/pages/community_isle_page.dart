import 'package:flutter/material.dart';
import '../theme/colors.dart';
import '../data/island_groups.dart';

/// 社区岛详情页 — 兴趣/学习/形象群岛的 18 个子岛 + 情感避坑灯塔（v1）
///
/// v1 为「岛屿门面页」：展示岛训定位 + 板块内容 + 核心功能 + 话题广场空态。
/// 社区帖子流（话题广场/同好组队）后续版本接入后端后填充。
/// 自律四岛不进本页（仍走既有 IslandDetailPage 打卡体系）。
class CommunityIslePage extends StatelessWidget {
  final String groupName;
  final SubIsle isle;
  final bool isLighthouse;

  const CommunityIslePage({super.key, required this.groupName, required this.isle})
      : isLighthouse = false;

  const CommunityIslePage.lighthouse({super.key})
      : groupName = '独立航区',
        isle = kLighthouseIsle,
        isLighthouse = true;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.abyss,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _NavBar(groupName: groupName),
            Expanded(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _HeroCard(isle: isle, isLighthouse: isLighthouse),
                    const SizedBox(height: 16),
                    _SectionLabel('板块内容 · TOPICS'),
                    const SizedBox(height: 10),
                    _ChipWrap(
                      items: isle.topics,
                      highlight: false,
                    ),
                    const SizedBox(height: 18),
                    _SectionLabel('核心功能 · FEATURES'),
                    const SizedBox(height: 10),
                    _ChipWrap(
                      items: _coreFuncs(),
                      highlight: true,
                    ),
                    const SizedBox(height: 22),
                    const _EmptyState(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<String> _coreFuncs() {
    if (isLighthouse) return ['案例讨论', '匿名提问', '经验分享'];
    // 核心功能随群岛口径：兴趣=晒帖/组队，学习=打卡/问答，形象=晒图/测评
    switch (groupName) {
      case '兴趣群岛':
        return ['兴趣晒帖', '话题广场', '同好组队'];
      case '学习群岛':
        return ['学习打卡', '资料分享', '经验问答'];
      case '形象提升群岛':
        return ['真人改造晒图', '避坑帖子', '好物测评'];
      default:
        return ['话题广场', '经验交流', '避坑分享'];
    }
  }
}

// ── 顶部导航条 ──────────────────────────────────────────

class _NavBar extends StatelessWidget {
  final String groupName;
  const _NavBar({required this.groupName});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 6, 16, 4),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.arrow_back_ios_new, size: 18, color: AppColors.gold),
          ),
          Expanded(
            child: Text(
              groupName,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Cinzel',
                fontSize: 12,
                letterSpacing: 3,
                color: AppColors.gold,
              ),
            ),
          ),
          const SizedBox(width: 48),
        ],
      ),
    );
  }
}

// ── 岛屿门面卡 ──────────────────────────────────────────

class _HeroCard extends StatelessWidget {
  final SubIsle isle;
  final bool isLighthouse;
  const _HeroCard({required this.isle, required this.isLighthouse});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: AppColors.detailGradient,
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.25)),
        boxShadow: AppColors.cardShadow,
      ),
      child: Column(
        children: [
          // 岛屿徽标
          Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  AppColors.gold.withValues(alpha: 0.5),
                  Colors.transparent,
                ],
              ),
              border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
              boxShadow: [
                BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 14, offset: const Offset(0, 4)),
              ],
            ),
            alignment: Alignment.center,
            child: Text(isle.emoji, style: const TextStyle(fontSize: 32)),
          ),
          const SizedBox(height: 12),
          // 岛名 + 英文
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(isle.name,
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Color(0xFFF4FAFF), letterSpacing: 1)),
              const SizedBox(width: 8),
              Text(isle.en,
                  style: const TextStyle(fontFamily: 'Cinzel', fontSize: 10, color: AppColors.copper, letterSpacing: 3)),
            ],
          ),
          const SizedBox(height: 8),
          // 岛训/定位
          Text(
            isle.intro,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.6,
              color: isLighthouse ? AppColors.goldLight : AppColors.textSecondary,
            ),
          ),
          if (isLighthouse) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: AppColors.gold.withValues(alpha: 0.5)),
                color: AppColors.gold.withValues(alpha: 0.08),
              ),
              child: const Text(
                '导向自我成长 · 拒绝对立引战',
                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.goldLight),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ── 段落标题（渐变线 + Cinzel，与旧 _SectionTitle 同语言） ──

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Container(
          height: 1,
          decoration: const BoxDecoration(
            gradient: LinearGradient(colors: [Colors.transparent, AppColors.goldHalf]),
          ),
        )),
        const SizedBox(width: 10),
        Text(text.toUpperCase(),
            style: const TextStyle(fontFamily: 'Cinzel', fontSize: 11, letterSpacing: 3, color: AppColors.gold)),
        const SizedBox(width: 10),
        Expanded(child: Container(
          height: 1,
          decoration: const BoxDecoration(
            gradient: LinearGradient(colors: [AppColors.goldHalf, Colors.transparent]),
          ),
        )),
      ],
    );
  }
}

// ── 内容 chips ──────────────────────────────────────────

class _ChipWrap extends StatelessWidget {
  final List<String> items;
  final bool highlight; // true=金色（核心功能），false=常规（板块内容）
  const _ChipWrap({required this.items, required this.highlight});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: items
          .map((t) => Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  color: highlight
                      ? AppColors.gold.withValues(alpha: 0.10)
                      : Colors.white.withValues(alpha: 0.05),
                  border: Border.all(
                    color: highlight
                        ? AppColors.gold.withValues(alpha: 0.45)
                        : AppColors.cardBorder,
                  ),
                ),
                child: Text(
                  t,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: highlight ? FontWeight.w700 : FontWeight.w500,
                    color: highlight ? AppColors.goldLight : AppColors.textPrimary,
                  ),
                ),
              ))
          .toList(),
    );
  }
}

// ── 话题广场空态（v1 占位，社区流后接） ─────────────────

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: Colors.white.withValues(alpha: 0.03),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        children: [
          Opacity(
            opacity: 0.85,
            child: Text('⛵', style: const TextStyle(fontSize: 34)),
          ),
          const SizedBox(height: 10),
          const Text('话题广场开辟中',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFFF4FAFF), letterSpacing: 1)),
          const SizedBox(height: 6),
          const Text(
            '本岛社区首航即将开放\n先去周边海域看看同好们的航迹',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5, height: 1.7, color: AppColors.textHint),
          ),
        ],
      ),
    );
  }
}
