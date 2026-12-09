/// v2.9.16 阶段6 内置表情包 manifest：随包分发（本地即时渲染 = 天然缓存命中），
/// 素材为 Twemoji 72x72（CC-BY 4.0，署名见 assets/stickers/LICENSE.md）。
/// 消息只存 stickerId/packageId，不内嵌图片字节；用户自定义上传/收藏放二期。
library;

import 'dart:convert';

class StickerPack {
  final String packageId;
  final String title;
  final List<StickerItem> items;
  const StickerPack(this.packageId, this.title, this.items);
}

class StickerItem {
  final String stickerId;
  final String assetPath; // 随包 asset（本地缓存命中）
  const StickerItem(this.stickerId, this.assetPath);
}

/// 原生 emoji 页（并入选择器）：单字符发送为文字消息（msgType=text）
const List<String> kEmojiPageChars = <String>[
  '😀', '😁', '😂', '🤣', '😊', '😍', '😘', '😜',
  '🤔', '🤗', '😅', '😎', '🥳', '😭', '😡', '🥺',
  '👍', '👎', '🙏', '👏', '🤝', '💪', '🎉', '💯',
  '🔥', '❤️', '💔', '✨', '🌟', '⚡', '🌸', '🍀',
];

const List<StickerPack> kStickerPacks = <StickerPack>[
  StickerPack('pack_daily', '日常', <StickerItem>[
    StickerItem('grinning', 'assets/stickers/pack_daily/grinning.png'),
    StickerItem('joy', 'assets/stickers/pack_daily/joy.png'),
    StickerItem('smile', 'assets/stickers/pack_daily/smile.png'),
    StickerItem('heart_eyes', 'assets/stickers/pack_daily/heart_eyes.png'),
    StickerItem('thinking', 'assets/stickers/pack_daily/thinking.png'),
    StickerItem('sob', 'assets/stickers/pack_daily/sob.png'),
    StickerItem('rage', 'assets/stickers/pack_daily/rage.png'),
    StickerItem('thumbsup', 'assets/stickers/pack_daily/thumbsup.png'),
    StickerItem('pray', 'assets/stickers/pack_daily/pray.png'),
    StickerItem('party', 'assets/stickers/pack_daily/party.png'),
    StickerItem('hundred', 'assets/stickers/pack_daily/hundred.png'),
    StickerItem('fire', 'assets/stickers/pack_daily/fire.png'),
    StickerItem('cat', 'assets/stickers/pack_daily/cat.png'),
    StickerItem('dog', 'assets/stickers/pack_daily/dog.png'),
    StickerItem('heart', 'assets/stickers/pack_daily/heart.png'),
    StickerItem('sparkles', 'assets/stickers/pack_daily/sparkles.png'),
  ]),
  StickerPack('pack_sea', '航海', <StickerItem>[
    StickerItem('anchor', 'assets/stickers/pack_sea/anchor.png'),
    StickerItem('wave', 'assets/stickers/pack_sea/wave.png'),
    StickerItem('ship', 'assets/stickers/pack_sea/ship.png'),
    StickerItem('compass', 'assets/stickers/pack_sea/compass.png'),
    StickerItem('map', 'assets/stickers/pack_sea/map.png'),
    StickerItem('island', 'assets/stickers/pack_sea/island.png'),
    StickerItem('sailboat', 'assets/stickers/pack_sea/sailboat.png'),
    StickerItem('octopus', 'assets/stickers/pack_sea/octopus.png'),
    StickerItem('shark', 'assets/stickers/pack_sea/shark.png'),
    StickerItem('whale', 'assets/stickers/pack_sea/whale.png'),
    StickerItem('trophy', 'assets/stickers/pack_sea/trophy.png'),
    StickerItem('moneybag', 'assets/stickers/pack_sea/moneybag.png'),
    StickerItem('zap', 'assets/stickers/pack_sea/zap.png'),
    StickerItem('sun', 'assets/stickers/pack_sea/sun.png'),
    StickerItem('milkyway', 'assets/stickers/pack_sea/milkyway.png'),
    StickerItem('fish', 'assets/stickers/pack_sea/fish.png'),
  ]),
];

/// stickerId → asset 路径（气泡渲染用；未知 id 返回 null → 渲染占位）
String? stickerAssetPath(String packageId, String stickerId) {
  for (final StickerPack p in kStickerPacks) {
    if (p.packageId != packageId) continue;
    for (final StickerItem it in p.items) {
      if (it.stickerId == stickerId) return it.assetPath;
    }
  }
  return null;
}

/// v3.x stickerId → 友好文案（闹市列表预览/引用摘要展示用，与气泡图无关）。
/// 未知 stickerId 由调用方兜底【表情包】；新增表情记得同步补文案。
const Map<String, String> kStickerLabels = <String, String>{
  // pack_daily 日常
  'grinning': '大笑', 'joy': '笑哭', 'smile': '微笑', 'heart_eyes': '花痴',
  'thinking': '思考', 'sob': '大哭', 'rage': '暴怒', 'thumbsup': '点赞',
  'pray': '合十', 'party': '庆祝', 'hundred': '满分', 'fire': '火',
  'cat': '猫', 'dog': '狗', 'heart': '爱心', 'sparkles': '闪亮',
  // pack_sea 航海
  'anchor': '锚', 'wave': '浪', 'ship': '船', 'compass': '罗盘',
  'map': '地图', 'island': '岛', 'sailboat': '帆船', 'octopus': '章鱼',
  'shark': '鲨鱼', 'whale': '鲸', 'trophy': '奖杯', 'moneybag': '钱袋',
  'zap': '闪电', 'sun': '太阳', 'milkyway': '银河', 'fish': '鱼',
};

/// 群消息 content 的列表预览友好化（闹市群条目摘要/引用摘要共用）：
/// - sticker JSON（含 stickerId）→【文案】，未知 id 兜底【表情包】
/// - image JSON（含 thumbKey）→ [图片]
/// - 普通文本原样返回；解析失败原样返回（不吞内容）
String friendlyGroupPreview(String content) {
  final String s = content.trim();
  if (!s.startsWith('{') || !s.endsWith('}')) return content;
  try {
    final dynamic j = jsonDecode(s);
    if (j is Map<String, dynamic>) {
      if (j['stickerId'] is String) {
        final String? label = kStickerLabels[j['stickerId'] as String];
        return '【${label ?? '表情包'}】';
      }
      if (j['thumbKey'] is String) return '[图片]';
    }
  } catch (_) {
    // 非 JSON 内容原样返回
  }
  return content;
}
