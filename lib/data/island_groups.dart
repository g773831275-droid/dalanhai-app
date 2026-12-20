/// 海图群岛静态配置 — v2 海图版主页（2026-12-20）
///
/// ⚠️ 边界约定：
/// - 自律四岛（打卡体系）仍以 models.dart 的 Island.all 为唯一数据源，
///   本文件只补充其在海图上的坐标与插画映射（id 关联：qingxin/jieyan/jianshen/zaoshui）。
/// - 兴趣/学习/形象三个群岛与情感避坑灯塔是「社区内容岛」（兴趣晒帖/话题广场），
///   v1 不接入本地打卡与后端岛屿 key（避开 AGENTS.md §7 岛屿双命名空间陷阱），
///   后续接社区话题时再与后端对齐 key。
/// - 未建设岛屿仅远景占位，不可点击（产品口径：不伪装成可用）。
library;

import 'package:flutter/widgets.dart';

/// 社区子岛（兴趣/学习/形象群岛的子小岛 + 情感避坑灯塔）
class SubIsle {
  final String id;
  final String name;
  final String en;       // 英文短名（Cinzel 装饰用）
  final String emoji;
  final String intro;    // 一句定位（岛训）
  final List<String> topics; // 板块内容

  const SubIsle({
    required this.id,
    required this.name,
    required this.en,
    required this.emoji,
    required this.intro,
    required this.topics,
  });
}

/// 群岛聚合（海图上的聚合节点）
class IsleGroup {
  final String id;
  final String name;
  final String en;
  final String asset;        // 群岛插画（assets/islands/ 下）
  final Alignment pos;       // 海图位置（Alignment 空间）
  final String coreFunc;     // 核心功能
  final List<SubIsle> isles;

  const IsleGroup({
    required this.id,
    required this.name,
    required this.en,
    required this.asset,
    required this.pos,
    required this.coreFunc,
    required this.isles,
  });
}

/// ── 群岛定义（按用户 2026-12-20 定稿清单）──

const List<IsleGroup> kIsleGroups = [
  IsleGroup(
    id: 'interest',
    name: '兴趣群岛',
    en: 'INTEREST ISLES',
    asset: 'assets/islands/cluster_interest.webp',
    pos: Alignment(-0.55, -0.14),
    coreFunc: '兴趣晒帖 · 话题广场 · 同好组队',
    isles: [
      SubIsle(id: 'game', name: '游戏岛', en: 'GAME', emoji: '🎮',
        intro: '组队开黑与游戏生活的交流港',
        topics: ['游戏组队', '游戏心得', '游戏装备交流']),
      SubIsle(id: 'travel', name: '旅行岛', en: 'TRIP', emoji: '🧭',
        intro: '出行攻略与路线实拍的集散地',
        topics: ['自驾', '出行攻略', '路线分享', '实拍游记']),
      SubIsle(id: 'sport', name: '运动岛', en: 'SPORT', emoji: '🏀',
        intro: '球类、骑行与徒步的运动营地',
        topics: ['球类', '骑行摩托', '户外徒步运动交流']),
      SubIsle(id: 'photo', name: '摄影岛', en: 'LENS', emoji: '📷',
        intro: '拍照技巧与作品分享的取景框',
        topics: ['拍照技巧', '设备分享', '作品晒图']),
      SubIsle(id: 'music', name: '音乐岛', en: 'TUNE', emoji: '🎸',
        intro: '歌曲乐器与 BGM 讨论的共鸣湾',
        topics: ['歌曲分享', '乐器交流', '短剧 BGM 讨论']),
      SubIsle(id: 'food', name: '美食岛', en: 'FEAST', emoji: '🍳',
        intro: '探店做饭与男性简餐的灶台',
        topics: ['探店', '居家做饭', '男性简餐食谱']),
      SubIsle(id: 'drama', name: '短剧岛', en: 'DRAMA', emoji: '🎬',
        intro: '短剧安利与避雷的观剧舱',
        topics: ['短剧吐槽', '剧集安利', '避雷分享']),
      SubIsle(id: 'novel', name: '小说岛', en: 'NOVEL', emoji: '📖',
        intro: '网文实体书与书单推荐的书房',
        topics: ['网文', '实体书阅读交流', '书单推荐']),
      SubIsle(id: 'fishing', name: '钓鱼岛', en: 'ANGLER', emoji: '🎣',
        intro: '钓点渔具与垂钓记录的码头',
        topics: ['钓点分享', '渔具交流', '垂钓记录']),
    ],
  ),
  IsleGroup(
    id: 'learning',
    name: '学习群岛',
    en: 'LEARNING ISLES',
    asset: 'assets/islands/cluster_learning.webp',
    pos: Alignment(0.0, 0.04),
    coreFunc: '学习打卡 · 资料分享 · 经验问答',
    isles: [
      SubIsle(id: 'finance', name: '理财岛', en: 'SAVE', emoji: '💰',
        intro: '存钱思维与理性规划的账本，不做收益承诺',
        topics: ['存钱思维', '摆脱月光', '副业分享', '低风险理财科普']),
      SubIsle(id: 'ai', name: 'AI 学习岛', en: 'AI LAB', emoji: '🤖',
        intro: 'AI 工具与提效实操的实验室',
        topics: ['AI 工具教程', 'AI 搞钱', 'AI 提效实操经验']),
      SubIsle(id: 'exam', name: '考研考公岛', en: 'EXAM', emoji: '📚',
        intro: '备考打卡与心态疏导的自习室',
        topics: ['备考打卡', '资料交换', '备考心态疏导']),
      SubIsle(id: 'lang', name: '外语岛', en: 'LINGO', emoji: '🗣️',
        intro: '外语学习打卡的瞭望台',
        topics: ['英语等外语学习打卡', '学习方法交流']),
      SubIsle(id: 'career', name: '职场破局岛', en: 'CAREER', emoji: '🧭',
        intro: '跳槽沟通与职场避坑的罗盘',
        topics: ['跳槽', '职场内卷破局', '向上沟通', '职场避坑']),
      SubIsle(id: 'startup', name: '创业岛', en: 'VENTURE', emoji: '⛵',
        intro: '轻创业思路与避坑复盘的船坞',
        topics: ['轻创业思路', '项目复盘', '避坑经验']),
    ],
  ),
  IsleGroup(
    id: 'image',
    name: '形象提升群岛',
    en: 'IMAGE ISLES',
    asset: 'assets/islands/cluster_image.webp',
    pos: Alignment(0.58, -0.14),
    coreFunc: '真人改造晒图 · 避坑帖子 · 好物测评',
    isles: [
      SubIsle(id: 'fashion', name: '穿搭岛', en: 'STYLE', emoji: '👔',
        intro: '男生穿搭与体态改善的试衣间',
        topics: ['男生穿搭思路', '平价服饰', '身材适配穿搭', '体态改善']),
      SubIsle(id: 'skincare', name: '护肤化妆岛', en: 'GROOM', emoji: '🧴',
        intro: '男士护肤与医美避坑的补给站',
        topics: ['控油祛痘', '男士护肤', '平价护肤', '医美避坑']),
      SubIsle(id: 'hair', name: '发型岛', en: 'HAIR', emoji: '💈',
        intro: '脸型发型与打理技巧的理发舱',
        topics: ['不同脸型发型推荐', '理发踩坑避雷', '打理技巧']),
    ],
  ),
];

/// 情感避坑灯塔 — 独立大型岛，不嵌套任何群岛（产品红线）
const SubIsle kLighthouseIsle = SubIsle(
  id: 'lighthouse',
  name: '情感避坑灯塔',
  en: 'LIGHTHOUSE',
  emoji: '🗼',
  intro: '导向自我成长与清醒认知，拒绝对立与引战',
  topics: ['恋爱套路识别', '婚恋清醒认知', '恋爱止损经验', '亲密关系自我成长'],
);

/// 情感避坑灯塔在海图上的位置（顶部居中，醒目）— 按岛屿页新版定稿校准
const Alignment kLighthousePos = Alignment(0.0, -0.52);

/// 未建设岛屿远景占位位置（右上角）
const Alignment kGhostPos = Alignment(0.64, -0.55);

/// 自律四岛海图位置（写死锚点，永不个性化漂移——老用户找岛效率红线）
/// 按岛屿页新版定稿：清心/健身/早睡近海一行，戒烟岛下方居中
const Map<String, Alignment> kSelfIslePos = {
  'qingxin': Alignment(-0.65, 0.38),
  'jieyan': Alignment(-0.36, 0.64),
  'jianshen': Alignment(0.15, 0.52),
  'zaoshui': Alignment(0.70, 0.52),
};

/// 自律四岛海图插画映射
const Map<String, String> kSelfIsleAsset = {
  'qingxin': 'assets/islands/isle_qingxin.webp',
  'jieyan': 'assets/islands/isle_jieyan.webp',
  'jianshen': 'assets/islands/isle_jianshen.webp',
  'zaoshui': 'assets/islands/isle_zaoshui.webp',
};
