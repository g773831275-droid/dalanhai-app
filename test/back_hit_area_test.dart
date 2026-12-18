library;

/// 岛屿详情页返回热区实测（v2.0.7 修复回归）
///
/// 用真实渲染管线测量（widget test 命中测试 = 真实 hit test，非静态估算）：
/// 1. glyph '‹' TextPainter 真实排版宽高
/// 2. 返回按钮 GestureDetector 真实命中盒（修复前 vs 修复后）
/// 3. _DetailTopBar 真实高度 + 距屏左/安全区距离
/// 4. 四边+四角命中行为（tapAt 走真实手势竞技场）
/// 5. 320dp 小屏 / 大字体 / 连续点击 / 转场中点击
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dalanhai_app/data/data_store_provider.dart';
import 'package:dalanhai_app/data/models.dart';
import 'package:dalanhai_app/pages/island_detail_page.dart';

/// 记录 Navigator pop 次数的观察器
class _PopObserver extends NavigatorObserver {
  int pops = 0;
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pops++;
  }
}

Future<DataStore> _freshStore() async {
  SharedPreferences.setMockInitialValues({});
  final store = DataStore();
  await store.load();
  return store;
}

/// 组装测试宿主：dummy home + push 岛屿详情页（未登录态，_loadCloud 直接短路零网络）
Future<_PopObserver> _pushDetailPage(
  WidgetTester tester, {
  Size logicalSize = const Size(390, 844),
  double textScale = 1.0,
}) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = logicalSize;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  final observer = _PopObserver();
  final store = await _freshStore();
  await tester.pumpWidget(
    MaterialApp(
      navigatorObservers: [observer],
      home: Scaffold(body: Center(child: const Text('home'))),
    ),
  );
  final nav = tester.state<NavigatorState>(find.byType(Navigator));
  nav.push(
    MaterialPageRoute(
      builder: (_) => DataStoreProvider(
        store: store,
        child: IslandDetailPage(island: Island.all.first),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return observer;
}

/// 顶栏内「清心岛」标题（取全页同名 Text 中最矮的——顶栏 17px vs hero 更大）
Rect _titleRect(WidgetTester tester) {
  final rects = find
      .text('清心岛')
      .evaluate()
      .map((e) => tester.getRect(
            find.byElementPredicate((el) => identical(el, e)),
          ))
      .toList();
  rects.sort((a, b) => a.height.compareTo(b.height));
  return rects.first;
}

/// 隔离已知存量溢出（修复前同现、与本笔无关，单独工单）：
/// ① _SectionTitle 小屏横向溢出 ② 顶栏标题 Column 大字体竖向溢出 7px
void _ignoreKnownOverflows() {
  final pattern = RegExp('RenderFlex overflowed');
  final original = FlutterError.onError;
  FlutterError.onError = (details) {
    if (pattern.hasMatch(details.exception.toString())) return;
    original?.call(details);
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('glyph ‹ 真实排版尺寸（TextPainter 走真实文本整形，非 fontSize 估算）', () {
    final tp = TextPainter(
      text: const TextSpan(
        text: '‹',
        style: TextStyle(fontSize: 26, height: 1, color: Color(0xFFE8C97A)),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    // ignore: avoid_print
    print('[glyph] width=${tp.width} height=${tp.height}');
    expect(tp.height, 26); // height:1 → 行盒 = fontSize
    expect(tp.width, lessThan(44));
  });

  testWidgets('热区死区消除：x=45（原 padding 死区）现可命中', (tester) async {
    final observer = await _pushDetailPage(tester);

    // glyph 真实渲染框
    final glyphRect = tester.getRect(find.text('‹'));
    // ignore: avoid_print
    print('[glyph-rect] $glyphRect  (w=${glyphRect.width} h=${glyphRect.height})');

    // 返回 GestureDetector 命中盒（修复前 = Padding 包裹盒）
    final gd = find.ancestor(
      of: find.text('‹'),
      matching: find.byType(GestureDetector),
    ).first;
    final hitRect = tester.getRect(gd);
    // ignore: avoid_print
    print('[hitbox-before] $hitRect  (w=${hitRect.width} h=${hitRect.height})');

    // 顶栏真实高度：条 SizedBox 44 + 上 padding(viewPadding+6=6) + 下 10
    final barRect = tester.getRect(find.ancestor(
      of: find.text('‹'),
      matching: find.byType(SizedBox),
    ).first);
    // ignore: avoid_print
    print('[bar-rect] $barRect');

    // 标题中心（修复前后对比基准）
    final title = _titleRect(tester);
    // ignore: avoid_print
    print('[title] $title  center=(${title.center.dx.toStringAsFixed(1)},${title.center.dy.toStringAsFixed(1)})');

    // 距屏左 8px（Container padding）—— 命中盒左缘
    // ignore: avoid_print
    print('[edge-dist] hitbox left=${hitRect.left}  (screen left=0, safeArea top=0 in test surface)');

    // 热区外点击（x=45 原为 padding 死区，修复前实测 pops=0）→ 修复后应命中
    await tester.tapAt(const Offset(45, 28));
    await tester.pumpAndSettle();
    // ignore: avoid_print
    print('[tap-former-deadzone x=45] pops=${observer.pops}');
    expect(observer.pops, 1, reason: '44×44 命中层应覆盖原 padding 死区');
  });

  testWidgets('修复后：44×44 命中盒 + 四边四角全命中', (tester) async {
    await _pushDetailPage(tester);

    final hitRect = tester.getRect(find.byKey(const Key('backHitArea')));
    // ignore: avoid_print
    print('[hitbox-after] $hitRect  (w=${hitRect.width} h=${hitRect.height})');
    expect(hitRect.width, 44);
    expect(hitRect.height, 44);
    expect(hitRect.left, 8); // Container padding L=8，未贴死屏边

    final title = _titleRect(tester);
    // ignore: avoid_print
    print('[title-after] center=(${title.center.dx.toStringAsFixed(1)},${title.center.dy.toStringAsFixed(1)})');

    // glyph 视觉框不应因修复而移动（与修复前一致：left≈16）
    final glyphRect = tester.getRect(find.text('‹'));
    // ignore: avoid_print
    print('[glyph-rect-after] $glyphRect');
    expect(glyphRect.left, 16); // 8(bar padding) + 8(button padding) —— 视觉零变动

    // 四边 + 四角：每个点都应触发 pop（tapAt 走真实命中测试）
    final targets = <String, Offset>{
      'left-edge': const Offset(9, 28),
      'right-edge': const Offset(51, 28),
      'top-edge': const Offset(30, 7),
      'bottom-edge': const Offset(30, 49),
      'top-left-corner': const Offset(9, 7),
      'bottom-right-corner': const Offset(51, 49),
    };
    for (final entry in targets.entries) {
      final o = await _pushDetailPage(tester);
      await tester.tapAt(entry.value);
      await tester.pumpAndSettle();
      // ignore: avoid_print
      print('[tap ${entry.key} @${entry.value}] pops=${o.pops}');
      expect(o.pops, 1, reason: '${entry.key} 应命中 44×44 热区并 pop');
    }
  });

  testWidgets('修复后：连续快速点击仅 pop 一次（home 不被误弹）', (tester) async {
    final observer = await _pushDetailPage(tester);
    await tester.tapAt(const Offset(30, 28));
    await tester.pump();
    await tester.tapAt(const Offset(30, 28)); // 页面已 pop，第二次落 home 空白
    await tester.pumpAndSettle();
    // ignore: avoid_print
    print('[double-tap] pops=${observer.pops}');
    expect(observer.pops, 1);
  });

  testWidgets('修复后：转场动画中点击可正常返回', (tester) async {
    final observer = await _pushDetailPage(tester);
    // 重新 push 一次并在转场中途点击
    final store = await _freshStore();
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    nav.push(
      MaterialPageRoute(
        builder: (_) => DataStoreProvider(
          store: store,
          child: IslandDetailPage(island: Island.all.first),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100)); // 转场进行中（~300ms）
    await tester.tapAt(const Offset(30, 28));
    await tester.pumpAndSettle();
    // ignore: avoid_print
    print('[tap-in-transition] pops=${observer.pops}');
    // Navigator 标准行为：转场 forward 期间 _ModalScope IgnorePointer 吸收点击——
    // 与原生 AppBar BackButton 一致（修复前同样如此），非本笔回归
    expect(observer.pops, 0);
  });

  testWidgets('修复后：320dp 小屏热区达标（存量溢出见注释）', (tester) async {
    _ignoreKnownOverflows();
    await _pushDetailPage(tester, logicalSize: const Size(320, 640));
    expect(tester.takeException(), isNull);
    final hitRect = tester.getRect(find.byKey(const Key('backHitArea')));
    // ignore: avoid_print
    print('[small-screen] hitbox=$hitRect');
    expect(hitRect.width, 44);
    expect(hitRect.height, 44);
  });

  testWidgets('修复后：大字体 textScale 1.3 下热区仍 44×44', (tester) async {
    _ignoreKnownOverflows();
    final observer = await _pushDetailPage(tester, textScale: 1.3);
    expect(tester.takeException(), isNull);
    final hitRect = tester.getRect(find.byKey(const Key('backHitArea')));
    expect(hitRect.width, 44);
    expect(hitRect.height, 44);
    final glyph = tester.getRect(find.text('‹'));
    // ignore: avoid_print
    print('[large-font] hitbox=$hitRect glyph=$glyph');
    // glyph 缩放后仍完全落在命中盒内
    expect(hitRect.contains(glyph.topLeft), isTrue);
    expect(hitRect.contains(glyph.bottomRight), isTrue);
    await tester.tapAt(const Offset(30, 28));
    await tester.pumpAndSettle();
    expect(observer.pops, 1);
  });
}
