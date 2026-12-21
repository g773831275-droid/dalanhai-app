library;

/// 主页点赞回包重查回归测试（2026-12-22 修复回归）
///
/// 锁定修复机制：点赞在途期间发生整列表重拉（clear+addAll，旧下标全部失效）
/// 时，回包/回滚一律按 postId 重新 indexWhere——
/// ① 原帖仍在：只更新该 postId；
/// ② 原帖已消失：无异常、无错位、旧下标处帖子不被误写；
/// ③ 新列表插入其他帖子占住旧下标：不得更新到新下标对应的帖子。
///
/// 触发「在途重拉」用公共入口：CaptainTab 走 kCaptainRefreshSignal（双击
/// 船长 Tab 同款刷新链路）；UserProfilePage 走 RefreshIndicator 下拉（真实
/// 用户唯一重拉入口）。网络层 package:http MockClient 注入（同
/// captain_stats_sync_test 模式）。
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dalanhai_app/data/data_store_provider.dart';
import 'package:dalanhai_app/services/cloud_api.dart';
import 'package:dalanhai_app/services/cloud_feed.dart';
import 'package:dalanhai_app/services/cloud_models.dart';
import 'package:dalanhai_app/services/social_state.dart';
import 'package:dalanhai_app/pages/user_profile_page.dart';
import 'package:dalanhai_app/tabs/captain_tab.dart';
import 'package:dalanhai_app/widgets/cloud_post_card.dart';

http.Response _ok(Map<String, dynamic> data) => http.Response.bytes(
      utf8.encode(jsonEncode({'code': 0, 'msg': 'success', 'data': data})),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

http.Response _notFound() => http.Response.bytes(
      utf8.encode(jsonEncode({'code': -1, 'msg': 'not found'})),
      404,
    );

Map<String, dynamic> _post(int id, {int likeCount = 0, bool liked = false}) => {
      'postId': id,
      'type': 'text',
      'content': '帖子$id 的正文内容',
      'author': {'uid': 1, 'nickname': '作者$id', 'avatar': null},
      'coverKey': null,
      'coverKeys': <dynamic>[],
      'island': null,
      'tags': <dynamic>[],
      'likeCount': likeCount,
      'liked': liked,
      'commentCount': 0,
      'createdAt': '2026-12-21 10:00:00',
      'isTop': false,
    };

Map<String, dynamic> _profile(int uid, String nick, int posts) => {
      'uid': uid, 'nickname': nick, 'isSelf': uid == 1, 'following': false,
      'showSailLevelTag': false,
      'stats': {'posts': posts, 'following': 0, 'followers': 0, 'totalCheckins': 0, 'maxStreak': 0},
      'certificates': [],
    };

Finder _card(int postId) => find.byWidgetPredicate(
    (w) => w is CloudPostCard && w.post.postId == postId);

Finder _borderHeart(int postId) => find.descendant(
    of: _card(postId),
    matching: find.byWidgetPredicate((w) => w is Icon && w.icon == Icons.favorite_border));

Finder _filledHeart(int postId) => find.descendant(
    of: _card(postId),
    matching: find.byWidgetPredicate((w) => w is Icon && w.icon == Icons.favorite));

Finder _heartAny(int postId) => find.descendant(
    of: _card(postId),
    matching: find.byWidgetPredicate((w) =>
        w is Icon &&
        (w.icon == Icons.favorite || w.icon == Icons.favorite_border)));

Finder _countIn(int postId, String count) =>
    find.descendant(of: _card(postId), matching: find.text(count));

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    CaptainTab.refreshDebounce = Duration.zero;
    MeState.instance.clear();
    FollowState.instance.clear();
  });

  tearDown(() {
    CloudApi.instance.httpClientOverride = null;
    CloudApi.instance.configure(baseUrl: '');
    CloudApi.instance.token = null;
  });

  /// 滚动列表直到目标卡片进入 widget 树并滚入视口（懒加载列表兜底；
  /// 仅在树中≠在屏幕上，tap 会静默 miss，必须 ensureVisible）
  Future<void> scrollToCard(WidgetTester tester, Finder card) async {
    for (var i = 0; i < 20; i++) {
      if (card.evaluate().isNotEmpty) break;
      await tester.drag(find.byType(Scrollable).last, const Offset(0, -300));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.ensureVisible(card.first);
    await tester.pump();
  }

  /// 点亮 post 2 红心（乐观态，请求在途挂起于 likeGate）
  Future<void> tapHeart2(WidgetTester tester) async {
    await scrollToCard(tester, _card(2));
    await tester.tap(_heartAny(2), warnIfMissed: false);
    await tester.pump();
  }

  /// CaptainTab 场景公共装配：返回点赞在途闸门与可变列表引用
  /// （首载 [1,2,3]；刷新前测试改写它模拟服务端新状态）
  Future<({Completer<LikeResult> likeGate, List<Map<String, dynamic>> list})>
      pumpCaptain(WidgetTester tester) async {
    final likeGate = Completer<LikeResult>();
    final List<Map<String, dynamic>> currentList = [
      _post(1), _post(2, likeCount: 5), _post(3),
    ];
    CloudApi.instance.configure(baseUrl: 'https://mock.cloud');
    CloudApi.instance.token = 't';
    CloudApi.instance.httpClientOverride = MockClient((req) async {
      if (req.url.path == '/api/user/me') {
        return _ok({'id': 1, 'phone': '13800000000', 'nickname': '测试船长'});
      }
      if (req.url.path == '/api/user/1/profile') {
        return _ok(_profile(1, '测试船长', currentList.length));
      }
      if (req.url.path == '/api/user/1/posts' ||
          req.url.path == '/api/user/liked-posts') {
        return _ok({
          'total': currentList.length, 'page': 1, 'size': 10,
          'list': currentList,
        });
      }
      if (req.url.path == '/api/post/2/like') {
        final r = await likeGate.future;
        return _ok({'likeCount': r.likeCount, 'liked': r.liked});
      }
      return _notFound();
    });

    final store = DataStore();
    await store.load();
    store.login('测试船长', 'phone');
    await tester.pumpWidget(MaterialApp(
        home: DataStoreProvider(store: store, child: const CaptainTab())));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    return (likeGate: likeGate, list: currentList);
  }

  /// 场景 A：在途重拉后原帖仍在 → 只更新该 postId
  testWidgets('A: 重拉后原帖仍在，回包只更新该帖', (tester) async {
    final env = await pumpCaptain(tester);
    await tapHeart2(tester);
    expect(_filledHeart(2), findsOneWidget, reason: '乐观更新：红心即时点亮');

    // 在途期间整列表重拉（clear+addAll，内容不变）
    kCaptainRefreshSignal.value++;
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    env.likeGate.complete(const LikeResult(likeCount: 6, liked: true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.takeException(), isNull);
    expect(_countIn(2, '6'), findsOneWidget, reason: '原帖仍在：对账值 6 精确写入 post 2');
    expect(_filledHeart(2), findsOneWidget);
    expect(_countIn(1, '0'), findsOneWidget, reason: 'post 1 计数不受影响');
    expect(_countIn(3, '0'), findsOneWidget, reason: 'post 3 计数不受影响');
    expect(_borderHeart(1), findsOneWidget);
    expect(_borderHeart(3), findsOneWidget);
  });

  /// 场景 B：在途重拉后原帖消失 → 无异常、旧下标处帖子（post 3）不被误写
  testWidgets('B: 重拉后原帖消失，静默丢弃且不错位', (tester) async {
    final env = await pumpCaptain(tester);
    await tapHeart2(tester);
    expect(_filledHeart(2), findsOneWidget);

    // 在途重拉：新列表不含 post 2（旧乐观下标 i=1 现在是 post 3）
    env.list
      ..clear()
      ..addAll([_post(1), _post(3)]);
    kCaptainRefreshSignal.value++;
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    env.likeGate.complete(const LikeResult(likeCount: 6, liked: true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.takeException(), isNull, reason: '原帖已消失：无 RangeError/无异常');
    expect(_card(2), findsNothing);
    expect(_borderHeart(3), findsOneWidget,
        reason: '旧下标错位防护：post 3（现占原下标）不被误写为已赞');
    expect(_countIn(3, '0'), findsOneWidget, reason: 'post 3 计数不被误写为 6');
    expect(_countIn(1, '0'), findsOneWidget);
  });

  /// 场景 C：在途重拉新列表插入其他帖子占住旧下标 → 不更新到新下标对应帖
  testWidgets('C: 新列表插入其他帖子，不得更新到新下标对应的帖子', (tester) async {
    final env = await pumpCaptain(tester);
    await tapHeart2(tester);
    expect(_filledHeart(2), findsOneWidget);

    // 在途重拉：post 9 插队首（旧乐观下标 i=1 现在是 post 1）
    env.list
      ..clear()
      ..addAll([_post(9), _post(1), _post(3)]);
    kCaptainRefreshSignal.value++;
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    env.likeGate.complete(const LikeResult(likeCount: 6, liked: true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.takeException(), isNull);
    expect(_card(2), findsNothing);
    expect(_borderHeart(1), findsOneWidget,
        reason: '新下标错位防护：post 1（现占旧乐观下标）不被误写');
    expect(_countIn(1, '0'), findsOneWidget);
    expect(_countIn(9, '0'), findsOneWidget, reason: '新插入的 post 9 不被误写');
    expect(_countIn(3, '0'), findsOneWidget);
  });

  /// 场景 D（UserProfilePage）：下拉重拉后原帖消失 → 无异常、不错位
  testWidgets('D: 他人主页下拉重拉后原帖消失，静默丢弃不错位', (tester) async {
    final likeGate = Completer<LikeResult>();
    int postsFetches = 0; // /api/user/7/posts 拉取计数（首载 1 次 + 刷新 1 次）
    final List<Map<String, dynamic>> currentList = [
      _post(1), _post(2, likeCount: 5), _post(3),
    ];
    CloudApi.instance.configure(baseUrl: 'https://mock.cloud');
    CloudApi.instance.token = 't';
    CloudApi.instance.httpClientOverride = MockClient((req) async {
      if (req.url.path == '/api/user/7/profile') {
        return _ok(_profile(7, '目标船长', currentList.length));
      }
      if (req.url.path.contains('badge')) {
        return _ok({'has': false});
      }
      if (req.url.path == '/api/user/7/posts') {
        postsFetches++;
        return _ok({
          'total': currentList.length, 'page': 1, 'size': 10,
          'list': currentList,
        });
      }
      if (req.url.path == '/api/post/2/like') {
        final r = await likeGate.future;
        return _ok({'likeCount': r.likeCount, 'liked': r.liked});
      }
      return _notFound();
    });

    final store = DataStore();
    await store.load();
    await tester.pumpWidget(MaterialApp(
        home: DataStoreProvider(store: store, child: const UserProfilePage(uid: 7))));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tapHeart2(tester);
    expect(_filledHeart(2), findsOneWidget);

    // 下拉刷新 = 真实用户唯一重拉入口：clear + 全量重拉（post 2 不在新列表）。
    // tap 后视口停在 post 2 位置：循环向上 fling 回顶 + 触发 overscroll 刷新，
    // 以 mock 第二次拉取为完成判据。
    currentList
      ..clear()
      ..addAll([_post(1), _post(3)]);
    for (var i = 0; i < 15 && postsFetches < 2; i++) {
      await tester.fling(
          find.byType(RefreshIndicator), const Offset(0, 400), 1200);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(postsFetches, greaterThanOrEqualTo(2), reason: '下拉刷新已触发重拉');
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    likeGate.complete(const LikeResult(likeCount: 6, liked: true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.takeException(), isNull, reason: '原帖已消失：无 RangeError');
    expect(_card(2), findsNothing);
    expect(_borderHeart(3), findsOneWidget,
        reason: 'post 3（现占旧乐观下标）不被误写为已赞');
    expect(_countIn(3, '0'), findsOneWidget);
    expect(_countIn(1, '0'), findsOneWidget);
  });
}
