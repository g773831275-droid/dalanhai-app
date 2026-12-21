library;

/// 消息中心「评论回复」点击已删除内容 → 已读闭环回归测试（2026-12-22 修复）
///
/// 修复内容：_openTarget 探针 404 分支（评论/回复已删除、删帖级联删评论、
/// 帖主注销同一路径）此前 toast 后提前 return 绕过 _markRead → 服务端
/// read 恒 0、红点恒亮。修复后先完成已读闭环（复用现有接口/缓存/onChanged）
/// 再弹 toast。
///
/// 覆盖场景：
/// ① 探针 404 → 调用现有已读接口（ids 精确）
/// ② toast「该评论已删除」
/// ③ 条目红点消失 + NotificationCache 快照回写已读
/// ④ onChanged 触发（闹市入口角标按真实结果重拉）
/// ⑤ 重复点击幂等（已读后不再重复调已读接口）
/// ⑥ 已读接口失败 → 红点不消、快照不写已读（服务端未读=本地未读）
/// ⑦ 删帖级联删评论与目标评论已删除走同一探针 404 路径（同 ①）
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dalanhai_app/pages/notification_list_page.dart';
import 'package:dalanhai_app/services/cloud_api.dart';
import 'package:dalanhai_app/services/notification_cache.dart';
import 'package:dalanhai_app/services/social_state.dart';
import 'package:dalanhai_app/theme/colors.dart';

http.Response _ok(Map<String, dynamic> data) => http.Response.bytes(
      utf8.encode(jsonEncode({'code': 0, 'msg': 'success', 'data': data})),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

Map<String, dynamic> _notif({
  required int id,
  required String type,
  required int actorId,
  required String nickname,
  int? postId,
  int? commentId,
  bool read = false,
  String? excerpt,
}) => {
      'id': id,
      'type': type,
      'actorId': actorId,
      'actorNickname': nickname,
      'actorAvatar': null,
      'postId': postId,
      'commentId': commentId,
      'postExcerpt': excerpt,
      'read': read,
      'createdAt': DateTime.now().millisecondsSinceEpoch,
    };

/// 条目红点（hasUnread 时头像右上角 9×9 coral 圆点）
Finder _unreadDot(String excerpt) => find.descendant(
      of: find.ancestor(
          of: find.text(excerpt),
          matching: find.byType(InkWell)),
      matching: find.byWidgetPredicate((w) =>
          w is Container &&
          w.decoration is BoxDecoration &&
          (w.decoration as BoxDecoration).shape == BoxShape.circle &&
          (w.decoration as BoxDecoration).color == AppColors.coral),
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MeState.instance.clear();
    NotificationCache.instance.clearMem();
  });

  tearDown(() {
    CloudApi.instance.httpClientOverride = null;
    CloudApi.instance.configure(baseUrl: '');
    CloudApi.instance.token = null;
    MeState.instance.clear();
  });

  /// 公共装配：uid79 一条未读 reply 通知（橄榄盔甲，目标评论 2237 已删除），
  /// 探针固定 404（=目标评论已删除 / 删帖级联删评论 / 帖主注销同一路径），
  /// 已读接口行为与调用记录由 readFail / readCalls 控制。
  Future<({
    List<int> readCalls, // 每次 POST read 的 ids
    List<String> readAlls, // POST read-all 调用的 type（引用可观测）
    List<String> seen, // 全部请求路径
  })> pumpPage(
    WidgetTester tester, {
    bool readFail = false,
    VoidCallback? onChanged,
  }) async {
    final readCalls = <int>[];
    final readAlls = <String>[];
    final seen = <String>[];
    CloudApi.instance.configure(baseUrl: 'https://mock.cloud');
    CloudApi.instance.token = 't';
    CloudApi.instance.httpClientOverride = MockClient((req) async {
      seen.add('${req.method} ${req.url.path}');
      if (req.url.path == '/api/user/me') {
        return _ok({'id': 79, 'phone': '13800000000', 'nickname': '测试号01'});
      }
      if (req.url.path == '/api/user/notifications') {
        final type = req.url.queryParameters['type'];
        if (type == 'reply') {
          return _ok({
            'total': 1, 'page': 1, 'size': 20,
            'list': [
              _notif(
                id: 8020,
                type: 'reply',
                actorId: 1142,
                nickname: '橄榄盔甲',
                postId: 1142,
                commentId: 2237,
                excerpt: '给大家看看孩子们的优秀作业吧~',
              ),
            ],
          });
        }
        return _ok({'total': 0, 'page': 1, 'size': 20, 'list': []});
      }
      if (req.url.path == '/api/comments/2237/replies') {
        // 存在性探针：目标评论已删除（删帖级联/直接删评论/帖主注销同路径）
        return http.Response.bytes(
            utf8.encode(jsonEncode({'code': -1, 'msg': '评论不存在'})), 404);
      }
      if (req.url.path == '/api/user/notifications/read') {
        if (readFail) {
          return http.Response.bytes(
              utf8.encode(jsonEncode({'code': -1, 'msg': '已读失败'})), 500);
        }
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        readCalls.addAll((body['ids'] as List).cast<int>());
        return _ok({'updated': (body['ids'] as List).length});
      }
      if (req.url.path == '/api/user/notifications/read-all') {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        readAlls.add((body['type'] as String?) ?? '');
        return _ok({'updated': 1});
      }
      return http.Response.bytes(
          utf8.encode(jsonEncode({'code': -1, 'msg': 'not found'})), 404);
    });

    await tester.pumpWidget(MaterialApp(
        home: NotificationListPage(type: 'reply', onChanged: onChanged)));
    // 水合 + 静默刷新推进（无缓存首拉转圈）
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    return (
      readCalls: readCalls,
      readAlls: readAlls,
      seen: seen,
    );
  }

  testWidgets('探针 404 → 已读接口按真实未读 ids 调用 + toast + 红点消 + 缓存回写 + onChanged',
      (tester) async {
    int onChangedCalls = 0;
    final env = await pumpPage(tester,
        onChanged: () => onChangedCalls++);

    await tester.tap(find.text('给大家看看孩子们的优秀作业吧~'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 100));

    // ① 已读接口按真实未读 ids 调用
    expect(env.readCalls, [8020], reason: '探针 404 → 现有已读接口收到 [8020]');
    // ② toast
    expect(find.textContaining('该评论已删除'), findsOneWidget);
    // ③ 条目红点消失（read 置 true → hasUnread=false）
    expect(_unreadDot('给大家看看孩子们的优秀作业吧~'), findsNothing,
        reason: '已读闭环：条目红点消失');
    // ③b NotificationCache 快照回写已读
    final snap =
        await NotificationCache.instance.notifSnap(79, 'reply');
    expect(snap, isNotNull);
    expect(snap!.firstWhere((n) => n.id == 8020).read, isTrue,
        reason: '快照已回写 read=true');
    // ④ onChanged 触发（闹市入口角标按真实结果重拉）
    expect(onChangedCalls, greaterThanOrEqualTo(1),
        reason: 'onChanged 已触发 → 闹市角标按服务端真值刷新');
    // ⑦ 已删除帖子经级联删除 404 与本场景同一路径（探针 mock 同源），见注释
  });

  testWidgets('重复点击幂等：已读后再次点击不再调已读接口', (tester) async {
    final env = await pumpPage(tester);
    await tester.tap(find.text('给大家看看孩子们的优秀作业吧~'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 100));
    expect(env.readCalls, [8020]);

    // 第二次点击：read 已 true → unreadIds 空 → _markRead 直接 return
    await tester.tap(find.text('给大家看看孩子们的优秀作业吧~'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 100));
    expect(env.readCalls, [8020], reason: '重复点击幂等：未重复调用已读接口');
    expect(find.textContaining('该评论已删除'), findsWidgets,
        reason: '删除提示仍正常弹出（跳转拦截行为不变；第二次 toast 叠加显示）');
  });

  testWidgets('已读接口失败：红点不消、快照不写已读（无假消红点）', (tester) async {
    final env = await pumpPage(tester, readFail: true);
    await tester.tap(find.text('给大家看看孩子们的优秀作业吧~'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 100));

    expect(env.readCalls, isEmpty, reason: '失败调用不计入成功记录');
    expect(_unreadDot('给大家看看孩子们的优秀作业吧~'), findsOneWidget,
        reason: '已读失败：红点不消（服务端未读=本地未读）');
    final snap = await NotificationCache.instance.notifSnap(79, 'reply');
    if (snap != null && snap.isNotEmpty) {
      expect(snap.firstWhere((n) => n.id == 8020).read, isFalse,
          reason: '失败不写本地已读');
    }
    expect(find.textContaining('该评论已删除'), findsOneWidget,
        reason: '跳转拦截与提示行为不变');
  });

  testWidgets('全部已读：read-all 调用 + 条目红点全消', (tester) async {
    final env = await pumpPage(tester);
    await tester.tap(find.text('全部已读'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 100));

    expect(env.readAlls.length, 2,
        reason: 'reply 合并入口并发清 reply+comment 两类（既有行为不变）');
    expect(env.readAlls.toSet(), {'reply', 'comment'},
        reason: 'read-all 按 type 分别调用两类');
    expect(_unreadDot('给大家看看孩子们的优秀作业吧~'), findsNothing,
        reason: '全部已读：红点消失');
    final snap = await NotificationCache.instance.notifSnap(79, 'reply');
    expect(snap, isNotNull);
    expect(snap!.firstWhere((n) => n.id == 8020).read, isTrue);
  });
}
