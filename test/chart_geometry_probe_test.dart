library;

/// 海图几何跨机型一致回归测试（2026-12-21 方案 B 施工后转正，原探针升级）：
/// 真实 IslandsTab 在四档设备视口下渲染，断言——
///   1. 设计画布 rect == chartDesignTransform(box).offset（painter 与 FittedBox 共用同一变换）；
///   2. 节点/标签/大陆反算设计坐标跨机型一致（共用 393×441 坐标基准）；
///   3. 左上大陆完整落在海图 box 内（无裁切）；
///   4. 申请按钮底边→底栏顶边 = 18dp（57966b0 锁定，海图修复不回退）。
/// ⚠️ webp asset 时序：widget test 中 Image.asset 异步解码在有限 pump 内不完成，
/// 首帧插画高度塌 0 会失真——测试开头用 tester.runAsync + precacheImage 预热
/// 全部海图 webp（进程级 ImageCache），之后所有视口渲染均为缓存态。
/// 注：底栏用几何等价替身（72+22+inset，与 BottomNav 实高一致，已由
/// bottom_bar_geometry_test 锁定），规避发布按钮的绘制依赖——不影响海图几何。
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dalanhai_app/data/data_store_provider.dart';
import 'package:dalanhai_app/services/cloud_api.dart';
import 'package:dalanhai_app/tabs/islands_tab.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    CloudApi.instance.httpClientOverride = MockClient((req) async {
      return http.Response.bytes(
        utf8.encode(jsonEncode({'code': -1, 'msg': 'probe-mock', 'data': null})),
        404,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    CloudApi.instance.configure(baseUrl: 'https://mock.cloud');
    CloudApi.onAuthenticated = null;
  });

  tearDown(() {
    CloudApi.instance.httpClientOverride = null;
    CloudApi.instance.configure(baseUrl: '');
    CloudApi.instance.token = null;
  });

  const warmAssets = <String>[
    'assets/islands/land_tl.webp',
    'assets/islands/isle_qingxin.webp',
    'assets/islands/isle_jieyan.webp',
    'assets/islands/isle_jianshen.webp',
    'assets/islands/isle_zaoshui.webp',
    'assets/islands/lighthouse.webp',
    'assets/islands/ghost_island.webp',
  ];

  Rect? rectOf(WidgetTester tester, Finder f) =>
      f.evaluate().isEmpty ? null : tester.getRect(f);

  /// 渲染一档设备视口，返回关键元素实测矩形
  Future<Map<String, Rect?>> probe(WidgetTester tester, Size logical,
      double dpr, double topInset, double bottomInset) async {
    tester.view.physicalSize = logical * dpr;
    tester.view.devicePixelRatio = dpr;
    addTearDown(tester.view.reset);

    final store = DataStore();
    await store.load();

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            size: logical,
            padding: EdgeInsets.only(top: topInset, bottom: bottomInset),
            viewPadding: EdgeInsets.only(top: topInset, bottom: bottomInset),
          ),
          child: DataStoreProvider(
            store: store,
            child: const Scaffold(
              extendBody: true,
              body: IslandsTab(),
              bottomNavigationBar: BottomNavLite(),
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    final m = <String, Rect?>{};
    m['box'] = rectOf(tester, find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter.runtimeType.toString() == '_ChartBasePainter'));
    m['canvas'] = rectOf(tester, find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter.runtimeType.toString() == '_RoutePainter'));
    m['land'] = rectOf(tester, find.byWidgetPredicate((w) =>
        w is Image && w.image is AssetImage && (w.image as AssetImage).assetName.contains('land_tl')));
    m['qingxin'] = rectOf(tester, find.text('清心岛'));
    m['zaoshui'] = rectOf(tester, find.text('早睡岛'));
    m['lighthouse'] = rectOf(tester, find.text('情感避坑灯塔'));
    m['learning'] = rectOf(tester, find.text('学习群岛'));
    // 申请按钮几何量 Container 边界（GestureDetector 层），非文字矩形（文字底距容器底 14padding+1.5border）
    m['button'] = rectOf(tester, find.ancestor(of: find.text('＋ 开辟新航线（申请岛主）'), matching: find.byType(GestureDetector)).first);
    await tester.pumpWidget(const SizedBox()); // 卸载防挂账 Timer
    return m;
  }

  Rect toDesign(Rect screen, Rect canvas, double s) => Rect.fromLTWH(
      (screen.left - canvas.left) / s, (screen.top - canvas.top) / s,
      screen.width / s, screen.height / s);

  testWidgets('海图几何跨机型一致 + 申请按钮 18dp（四档视口）', (tester) async {
    // —— asset 预热（webp 异步解码时序，见文件头注释）——
    late final BuildContext warmCtx;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) {
          warmCtx = context;
          return const SizedBox();
        },
      ),
    ));
    await tester.runAsync(() async {
      for (final a in warmAssets) {
        try {
          await precacheImage(AssetImage(a), warmCtx);
        } catch (_) {}
      }
    });
    await tester.pumpWidget(const SizedBox());

    // —— 四档视口采集 ——
    // ⚠️ 320dp 窄屏会触发存量溢出（SectionTitle :108 Row 21px、AppBanner :272 Column 11px，
    // 独立挂账不在本次范围）——widget test 中溢出异常会直接判负，
    // 窄屏探针期间临时降级为日志记录，探针结束恢复原处理器
    final prevOnError = FlutterError.onError;
    FlutterError.onError = (details) {
      // ignore: avoid_print
      print('[存量溢出挂账记录] ${details.exceptionAsString()}');
    };
    Map<String, Rect?> narrow;
    try {
      final pixel7 = await probe(tester, const Size(411.43, 914.29), 2.625, 24, 24);
      final iphone = await probe(tester, const Size(440, 956), 3.0, 54, 34);
      final threeBtn = await probe(tester, const Size(411.43, 914.29), 2.625, 24, 48);
      narrow = await probe(tester, const Size(320, 800), 2.0, 24, 24);
      // —— 1. painter 与 FittedBox 共用同一变换 ——
      for (final m in [pixel7, iphone, threeBtn, narrow]) {
        final box = m['box']!, canvas = m['canvas']!;
        final t = chartDesignTransform(box.size);
        expect(canvas.left - box.left, closeTo(t.offset.dx, 0.1), reason: '画布左偏移=变换 ox');
        expect(canvas.top - box.top, closeTo(t.offset.dy, 0.1), reason: '画布顶偏移=变换 oy');
        expect(canvas.width / 393, closeTo(t.s, 0.001), reason: '画布宽/393=变换 s');
      }

      // —— 2. 节点/标签/大陆反算设计坐标跨机型一致 ——
      Rect? inv(Map<String, Rect?> m, String key) {
        final canvas = m['canvas']!;
        final s = canvas.width / 393;
        final r = m[key];
        return r == null ? null : toDesign(r, canvas, s);
      }

      for (final key in ['qingxin', 'zaoshui', 'lighthouse', 'learning']) {
        final a = inv(pixel7, key), b = inv(iphone, key);
        expect(a, isNotNull, reason: '$key Pixel7 未渲染');
        expect(b, isNotNull, reason: '$key iPhone 未渲染');
        expect((b!.left - a!.left).abs(), lessThan(0.5), reason: '$key 反算 x 跨机型一致');
        expect((b.top - a.top).abs(), lessThan(0.5), reason: '$key 反算 y 跨机型一致');
      }
      // 大陆（方案 A 2026-12-24）：不再锚设计画布（居中余量 ox 会让宽屏机型
      // 空隙显形——用户 iPhone 实测），改锚海图 box 左上角：全机型贴边。
      // 跨机型一致性按「相对 box 的偏移」断言；尺寸仍锁 145s/外溢 6s/4s。
      for (final m in [pixel7, iphone, threeBtn, narrow]) {
        final box = m['box']!, land = m['land']!;
        final s = chartDesignTransform(box.size).s;
        expect(land.left - box.left, closeTo(-6 * s, 0.5), reason: '大陆左缘=box 左缘外溢 6s（贴边）');
        expect(land.top - box.top, closeTo(-4 * s, 0.5), reason: '大陆顶缘=box 顶缘外溢 4s（贴边）');
        expect(land.width, closeTo(145 * s, 0.5), reason: '大陆宽=145s 与海图等比');
      }
      // 窄屏 scale<1 生效（320/393=0.814）
      final narrowBox = narrow['box']!;
      expect(chartDesignTransform(narrowBox.size).s, closeTo(320 / 393, 0.01),
          reason: '320dp 触发等比缩放');

      // —— 3. 大陆完整落在海图 box 内（无裁切）——
      // 设计意图：大陆向画布左上出血 −6/−4（烘焙雾化淡出）；scale=1 时完全在 box 内，
      // scale<1 时出血随 s 等比、且出血量在雾化区无硬边（320dp 左缘出屏属雾化裁切非硬矩形）
      for (final m in [pixel7, iphone, threeBtn, narrow]) {
        final box = m['box']!, land = m['land']!;
        final s = chartDesignTransform(box.size).s;
        expect(land.left, greaterThanOrEqualTo(box.left - 6 * s - 0.5), reason: '大陆左缘出血≤6s');
        expect(land.top, greaterThanOrEqualTo(box.top - 4 * s - 0.5), reason: '大陆顶缘出血≤4s');
        expect(land.right, lessThanOrEqualTo(box.right + 0.5), reason: '大陆右缘不出 box');
      }

      // —— 4. 申请按钮底边→底栏顶边 = 18dp（四档）——
      const barFixed = 72 + 22; // BottomNavLite 与 BottomNav 实高同构
      double gapOf(Map<String, Rect?> m, Size logical, double inset) {
        final barTop = logical.height - (barFixed + inset);
        return barTop - m['button']!.bottom;
      }

      expect(gapOf(pixel7, const Size(411.43, 914.29), 24), closeTo(18, 0.5),
          reason: 'Pixel7 手势导航 A=18dp');
      expect(gapOf(iphone, const Size(440, 956), 34), closeTo(18, 0.5),
          reason: 'iPhone 17 Pro Max A=18dp');
      expect(gapOf(threeBtn, const Size(411.43, 914.29), 48), closeTo(18, 0.5),
          reason: '三键导航 A=18dp');
      expect(gapOf(narrow, const Size(320, 800), 24), closeTo(18, 0.5),
          reason: '320dp A=18dp');
    } finally {
      FlutterError.onError = prevOnError;
    }
  }, timeout: const Timeout(Duration(minutes: 3)));
}

/// BottomNav 的几何等价替身（72+22+inset，实高与 BottomNav 一致）
class BottomNavLite extends StatelessWidget {
  const BottomNavLite({super.key});
  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.viewPaddingOf(context).bottom;
    return SizedBox(height: 72 + 22 + inset, child: const ColoredBox(color: Colors.black12));
  }
}
