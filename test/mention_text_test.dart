import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dalanhai_app/widgets/mention_text.dart';

/// v2.9.20 正文划词复制 + 外链识别回归：
/// - selectable=true → SelectableText（长按拖动选区、选区跨链接连续由引擎保证）
/// - selectable=false（卡片预览）→ 普通 Text，行为不变
/// - 正文 URL 段识别（复用群聊白名单口径）：轻点非白名单链接 → 风险提示对话框
void main() {
  testWidgets('selectable 开关切换渲染组件', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: Column(children: [
          MentionText(text: '正文可选', selectable: true),
          MentionText(text: '卡片预览不可选'),
        ]),
      ),
    ));
    expect(find.byType(SelectableText), findsOneWidget,
        reason: 'selectable=true 渲染 SelectableText（支持划词选区）');
    expect(find.text('正文可选'), findsOneWidget);
  });

  testWidgets('正文链接识别：轻点非白名单链接弹风险提示对话框', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: MentionText(text: '看看这个 https://evil.example.com/x 挺好'),
      ),
    ));
    await tester.tap(find.textContaining('evil.example.com', findRichText: true));
    await tester.pumpAndSettle();
    expect(find.text('即将离开大蓝海'), findsOneWidget,
        reason: '非白名单外链必须先弹风险提示（与群聊同口径）');
  });

  testWidgets('@提及与链接混排：@段高亮可点、URL 不吞 @文本', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: MentionText(text: 'https://bilibili.com/video 前缀 @磐石 后缀'),
      ),
    ));
    // bilibili 在白名单内：轻点直接 launchUrl（测试环境无浏览器静默失败，不弹对话框）
    await tester.tap(find.textContaining('bilibili.com', findRichText: true));
    await tester.pump();
    expect(find.text('即将离开大蓝海'), findsNothing,
        reason: '白名单链接直开，不弹风险提示');
    expect(find.textContaining('@磐石', findRichText: true), findsOneWidget,
        reason: 'URL 之外的 @提及文本保留');
  });
}
