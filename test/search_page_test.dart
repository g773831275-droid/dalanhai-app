// 搜索页 widget 测试（feat(search-ui) v1）：
// 覆盖：未登录引导态 / 初始态（历史+编辑精选标注）/ 提交结果渲染 /
// 320dp 小屏 / textScale 1.3 / 防抖 300ms / single-flight（同词不重发）
// 网络层用 CloudApi.httpClientOverride 注入 MockClient（dart:io 无法在 fakeAsync 驱动）
import 'dart:async';
import 'dart:convert';

import 'package:dalanhai_app/pages/search_page.dart';
import 'package:dalanhai_app/services/cloud_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

int _crewCalls = 0;
int _postCalls = 0;
late List<String> _requestedPaths;

http.Response _ok(Map<String, dynamic> data) => http.Response.bytes(
    utf8.encode(jsonEncode(<String, dynamic>{'code': 0, 'msg': 'ok', 'data': data})),
    200,
    headers: <String, String>{'Content-Type': 'application/json; charset=utf-8'});

Map<String, dynamic> _crewData(int total) => <String, dynamic>{
      'total': total,
      'page': 1,
      'size': 20,
      'list': <dynamic>[
        <String, dynamic>{'userId': 11, 'nickname': '张三', 'avatar': null},
      ],
    };

Map<String, dynamic> _postData(int total) => <String, dynamic>{
      'total': total,
      'page': 1,
      'size': 20,
      'list': <dynamic>[
        <String, dynamic>{
          'postId': 101,
          'type': 'text',
          'coverKey': null,
          'coverKeys': <dynamic>[],
          'content': '航海日记内容',
          'author': <String, dynamic>{
            'uid': 22,
            'nickname': '李四',
            'avatar': null,
            'closed': false,
          },
          'island': null,
          'tags': <dynamic>[],
          'likeCount': 0,
          'liked': false,
          'commentCount': 0,
          'isTop': false,
          'createdAt': '2026-12-23 06:00:00',
        },
      ],
    };

Future<void> _pumpPage(WidgetTester tester,
    {Size? size, double textScale = 1.0}) async {
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(size: size ?? const Size(1080, 2400), textScaleFactor: textScale),
      child: MaterialApp(home: SearchPage()),
    ),
  );
  await tester.pump();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, String>{});
    _crewCalls = 0;
    _postCalls = 0;
    _requestedPaths = <String>[];
    CloudApi.instance
      ..configure(baseUrl: 'http://test.local', token: 'fake-token')
      ..httpClientOverride = MockClient((req) async {
        _requestedPaths.add(req.url.toString());
        if (req.url.path.contains('crew/search')) {
          _crewCalls++;
          return _ok(_crewData(1));
        }
        if (req.url.path.contains('post/search')) {
          _postCalls++;
          return _ok(_postData(1));
        }
        return _ok(<String, dynamic>{});
      });
  });

  testWidgets('已登录初始态：显示历史区与「编辑精选」透明标注，精选词可点击', (tester) async {
    SharedPreferences.setMockInitialValues(<String, String>{
      'dalanhai_search_history': jsonEncode(<String>['上次搜过的词']),
    });
    await _pumpPage(tester);
    expect(find.text('搜索历史'), findsOneWidget);
    expect(find.text('上次搜过的词'), findsOneWidget);
    expect(find.text('编辑精选'), findsOneWidget);
    // 透明标注：人工整理 · 非算法热搜
    expect(find.text('人工整理 · 非算法热搜'), findsOneWidget);
  });

  testWidgets('未登录：显示引导态，不发搜索请求', (tester) async {
    CloudApi.instance.configure(baseUrl: 'http://test.local', token: null);
    await _pumpPage(tester);
    expect(find.text('登录后即可搜索船员与航海日志'), findsOneWidget);
    expect(_crewCalls, 0);
    expect(_postCalls, 0);
  });

  testWidgets('防抖 300ms 后自动搜索：船员横滑与日志单列渲染，回执分页字段被使用', (tester) async {
    await _pumpPage(tester);
    await tester.enterText(find.byType(TextField), '张三');
    // 防抖窗口内不应发请求
    await tester.pump(const Duration(milliseconds: 100));
    expect(_crewCalls, 0);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(); // 网络回包
    expect(find.text('张三'), findsNWidgets(2)); // 输入框 + 船员横滑昵称
    expect(find.text('船员'), findsOneWidget);
    expect(find.text('日志 · 共 1 条'), findsOneWidget);
    expect(find.text('航海日记内容'), findsOneWidget); // CloudPostCard 内容
  });

  testWidgets('single-flight：同词请求进行中不重发（Completer 挂起真测）', (tester) async {
    final Completer<void> gate = Completer<void>();
    CloudApi.instance.httpClientOverride = MockClient((req) async {
      if (req.url.path.contains('crew/search')) {
        _crewCalls++;
        if (_crewCalls == 1) await gate.future; // 第一次请求挂起
        return _ok(_crewData(1));
      }
      if (req.url.path.contains('post/search')) {
        _postCalls++;
        return _ok(_postData(1));
      }
      return _ok(<String, dynamic>{});
    });
    await _pumpPage(tester);
    await tester.enterText(find.byType(TextField), '张三');
    await tester.pump(const Duration(milliseconds: 400)); // 触发防抖 → 请求挂起
    expect(_crewCalls, 1);
    // 同词再次触发（trim 相同、请求仍进行中）→ single-flight 拦截
    await tester.enterText(find.byType(TextField), '张三 ');
    await tester.pump(const Duration(milliseconds: 400));
    expect(_crewCalls, 1, reason: '同词请求进行中不得重发');
    gate.complete();
    await tester.pump();
    expect(find.text('船员'), findsOneWidget); // 挂起的回包正常渲染
  });

  testWidgets('320dp 小屏 + textScale 1.3：初始态与结果态无溢出异常', (tester) async {
    SharedPreferences.setMockInitialValues(<String, String>{
      'dalanhai_search_history': jsonEncode(<String>['长历史词条测试一下']),
    });
    await _pumpPage(tester, size: const Size(320, 640), textScale: 1.3);
    expect(tester.takeException(), isNull);
    expect(find.text('编辑精选'), findsOneWidget);
    // 输入进入结果态
    await tester.enterText(find.byType(TextField), '张三');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('张三'), findsWidgets);
  });

  testWidgets('点空白收键盘：输入框失焦，且 chip 点击行为不受影响', (tester) async {
    await _pumpPage(tester);
    final node = tester.widget<TextField>(find.byType(TextField)).focusNode;
    expect(node?.hasFocus ?? false, isTrue); // autofocus 已聚焦
    await tester.tapAt(const Offset(200, 500)); // 初始态空白区
    await tester.pump();
    expect(node?.hasFocus ?? false, isFalse); // 空白点击收键盘
    // chip 点击行为不变：点「航海日记」精选词 → 发起普通搜索且不写入历史
    await tester.tap(find.text('航海日记'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 500));
    expect(_crewCalls, 1);
    expect(_postCalls, 1);
    final sp = await SharedPreferences.getInstance();
    expect(sp.getString('dalanhai_search_history'), isNull,
        reason: '精选词点击=普通搜索，不得写入历史');
  });

  testWidgets('键盘 search 动作提交后收键盘', (tester) async {
    await _pumpPage(tester);
    final node = tester.widget<TextField>(find.byType(TextField)).focusNode;
    await tester.enterText(find.byType(TextField), '张三');
    expect(node?.hasFocus ?? false, isTrue);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(node?.hasFocus ?? false, isFalse); // 提交后收键盘
    expect(_crewCalls, 1); // 主动提交已发出
    final sp = await SharedPreferences.getInstance();
    expect(sp.getString('dalanhai_search_history'), isNotNull,
        reason: '键盘 search=用户主动提交，写入历史');
  });

  testWidgets('清空输入回到初始态', (tester) async {
    await _pumpPage(tester);
    await tester.enterText(find.byType(TextField), '张三');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(find.text('日志 · 共 1 条'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '');
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('编辑精选'), findsOneWidget); // 回初始态
    expect(find.text('日志 · 共 1 条'), findsNothing);
  });

  testWidgets('连续输入保持焦点：自动搜触发后键盘不收（f07bc31 回归根因回归）', (tester) async {
    await _pumpPage(tester);
    final node = tester.widget<TextField>(find.byType(TextField)).focusNode!;
    int lostFocusCount = 0;
    node.addListener(() {
      if (!node.hasFocus) lostFocusCount++;
    });
    // 逐字输入，每字跨过 300ms 防抖窗口 → 防抖自动搜真实触发
    await tester.enterText(find.byType(TextField), '张');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.enterText(find.byType(TextField), '张三');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(); // 网络回包 setState 重建
    expect(_crewCalls, greaterThanOrEqualTo(1), reason: '自动搜确实发生了');
    expect(node.hasFocus, isTrue, reason: '连续输入/自动搜不得收键盘');
    expect(lostFocusCount, 0, reason: '输入期间不得发生任何失焦');
  });

  testWidgets('结果态点击输入区域外空白才失焦（真实外部点击）', (tester) async {
    await _pumpPage(tester);
    final node = tester.widget<TextField>(find.byType(TextField)).focusNode!;
    await tester.enterText(find.byType(TextField), '张三');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(node.hasFocus, isTrue, reason: '自动搜后仍保持焦点');
    // 点「日志 · 共 N 条」标题（无手势处理器的区域）→ 外层 GestureDetector 收键盘
    await tester.tap(find.text('日志 · 共 1 条'));
    await tester.pump();
    expect(node.hasFocus, isFalse, reason: '真正点击输入区域外才失焦');
  });
}
