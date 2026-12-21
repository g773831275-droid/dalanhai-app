library;

/// 底栏几何前提验证（2026-12-21「开辟新航线」贴底栏修复）：
/// Scaffold(extendBody:true) 下 body 的 MediaQuery.padding.bottom 是否恰好
/// 等于 BottomNav 实际渲染高度（72+22+viewPadding.bottom）。
/// 前提成立 ⇒ 槽位 bottom padding = paddingOf(bottom) + 18 可让
/// 「申请按钮底边→底栏顶边」全机型恒定 18dp，且不重复叠加安全区。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dalanhai_app/widgets/bottom_nav.dart';

void main() {
  Future<double> pumpAndReadBodyBottomInset(WidgetTester tester, double viewBottom) async {
    double? bodyBottom;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            size: const Size(411, 891),
            viewPadding: EdgeInsets.only(bottom: viewBottom),
            padding: EdgeInsets.only(bottom: viewBottom),
          ),
          child: Scaffold(
            extendBody: true,
            bottomNavigationBar: BottomNav(
              currentIndex: 0,
              onTabSelected: (_) {},
              onCompose: () {},
            ),
            body: Builder(
              builder: (context) {
                bodyBottom = MediaQuery.paddingOf(context).bottom;
                return const SizedBox.expand();
              },
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    return bodyBottom!;
  }

  testWidgets('前提：body padding.bottom = BottomNav 实高（inset 34 → 128）', (tester) async {
    final v = await pumpAndReadBodyBottomInset(tester, 34); // iPhone 17 Pro Max 口径
    expect(v, 72 + 22 + 34, reason: 'extendBody 下 body 底部 padding 应等于底栏实高');
  });

  testWidgets('前提：inset 0（Home 键机型）→ 94', (tester) async {
    final v = await pumpAndReadBodyBottomInset(tester, 0);
    expect(v, 94);
  });

  testWidgets('前提：inset 24（Pixel7 手势导航实测）→ 118', (tester) async {
    final v = await pumpAndReadBodyBottomInset(tester, 24);
    expect(v, 118);
  });

  testWidgets('前提：inset 48（Android 三键导航）→ 142', (tester) async {
    final v = await pumpAndReadBodyBottomInset(tester, 48);
    expect(v, 142);
  });
}
