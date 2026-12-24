import 'package:flutter_test/flutter_test.dart';

import 'package:dalanhai_app/services/chat_link_util.dart';

/// v2.9.20 评论外链识别回归（评论区 _buildContentSpans 复用 chat_link_util 工具）：
/// 切分正则 / 尾标点剥离 / 白名单主域匹配
void main() {
  test('URL 正则：命中到空白/中文标点为止', () {
    expect(
      kUrlPattern.allMatches('看这个 https://b23.tv/aW3Lcnr 挺好').map((m) => m.group(0)),
      ['https://b23.tv/aW3Lcnr'],
    );
    expect(
      kUrlPattern.firstMatch('结尾。https://x.com/a。后缀')!.group(0),
      'https://x.com/a',
      reason: '中文句号不进 URL 本体',
    );
  });

  test('尾标点剥离：右括号/句号剥除，路径保留', () {
    expect(trimTrailingPunctuation('https://x.com/a(1)'), 'https://x.com/a(1');
    expect(trimTrailingPunctuation('https://x.com/v1.'), 'https://x.com/v1');
    expect(trimTrailingPunctuation('https://x.com/a/b'), 'https://x.com/a/b');
  });

  test('白名单：主域匹配含子域', () {
    expect(isWhitelistedHost('douyin.com'), isTrue);
    expect(isWhitelistedHost('v.douyin.com'), isTrue);
    expect(isWhitelistedHost('b23.tv'), isFalse, reason: '短链域不在白名单，需走风险提示');
    expect(isWhitelistedHost('evil-douyin.com'), isFalse, reason: '仅后缀匹配不算命中');
  });
}
