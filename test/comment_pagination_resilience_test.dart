library;

/// 评论分页风暴修复回归测试（2026-12-22）
///
/// 背景：12-21 12:08 uid23 出口 IP 三分钟 411 读请求，post/195/comments
/// 拉取 94 次——页码由 _comments.length 推算（末页不满时卡死同一页）+
/// hasMore = list.length < total 末页恒真 + scrollToComment 失败静默循环重发。
///
/// 锁定修复机制：
/// ① 页码按服务端回执 r.page+1 推进，与列表长度解耦；
/// ② hasMore = 满页且未越过 total（末页不满立即到底）；
/// ③ scrollToComment 收到失败（403/429/5xx/退避封顶）立即中止，不重发同一页；
/// ④ single-flight（_loadingMore）+ 连续失败退避封顶。
///
/// 覆盖场景（创始人批准要求）：
/// A. total=44/size=10：第 5 页只请求一次并到底，无 page=6；
/// B. 目标评论不存在：定位有界（loadFirst+4 次 loadMore 即止，不拉满循环）；
/// C. 403 注入：同一页不连发（page=2 恰 1 次），后续触底退避不发请求；
/// D. 正常翻页、重复进入、服务端数据重复 id 注入下翻页不受列表长度影响。
/// 网络层 package:http MockClient 注入（同 captain_stats_sync_test 模式）。
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dalanhai_app/services/cloud_api.dart';
import 'package:dalanhai_app/widgets/comment_section.dart';

http.Response _ok(Map<String, dynamic> data) => http.Response.bytes(
      utf8.encode(jsonEncode({'code': 0, 'msg': 'success', 'data': data})),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

http.Response _err(int code, String msg) => http.Response.bytes(
      utf8.encode(jsonEncode({'code': code, 'msg': msg})),
      code,
    );

Map<String, dynamic> _comment(int id, {int replyCount = 0}) => {
      'commentId': id,
      'author': {'uid': (id % 20) + 1, 'nickname': '船长$id', 'avatar': null},
      'content': 'c$id',
      'createdAt': '2026-12-21 10:00:00',
      'likeCount': 0,
      'liked': false,
      'replyCount': replyCount,
      'isPostAuthor': false,
      'atUserIds': <dynamic>[],
    };

/// 分页 mock 状态（场景间隔离，每场景新建）
class _Mock {
  int total = 44; // post/195 一级评论总数（生产实查口径）
  final Map<String, int> pageHits = <String, int>{}; // 'page=N' → 请求次数
  final Map<int, int> failPages = <int, int>{}; // page → 注入的失败状态码（403/429/5xx）
  final Map<int, int> dupInjection = <int, int>{}; // page → 注入的重复 commentId

  /// 该 mock 的累计请求总数
  int get requests => pageHits.values.fold(0, (a, b) => a + b);
}

({CloudApi api, _Mock mock}) _harness() {
  final mock = _Mock();
  final api = CloudApi.instance;
  api.configure(baseUrl: 'https://mock.cloud');
  api.token = null; // 游客态（optionalAuth 放行）
  api.httpClientOverride = MockClient((req) async {
    final path = req.url.path;
    // 一级评论分页（loadFirst/loadMore）
    if (path.endsWith('/comments') && path.startsWith('/api/post/195/')) {
      final page = int.tryParse(req.url.queryParameters['page'] ?? '') ?? 1;
      mock.pageHits['page=$page'] = (mock.pageHits['page=$page'] ?? 0) + 1;
      if (mock.failPages.containsKey(page)) {
        return _err(mock.failPages[page]!, '请求过于频繁，请稍后再试');
      }
      const size = 10;
      final start = (page - 1) * size;
      final list = <Map<String, dynamic>>[];
      for (var i = 0; start + i < mock.total && i < size; i++) {
        list.add(_comment(start + i + 1));
      }
      // 注入重复 id（模拟服务端排序抖动导致跨页重叠）
      if (mock.dupInjection.containsKey(page) && list.isNotEmpty) {
        list[0] = _comment(mock.dupInjection[page]!);
      }
      return _ok({'total': mock.total, 'page': page, 'size': size, 'list': list});
    }
    // replies（预热/探针/兜底遍历）：replyCount 全 0 时不应触达；触达则回空页
    if (path.contains('/replies')) {
      return _ok({'total': 0, 'page': 1, 'size': 20, 'list': <dynamic>[]});
    }
    return _err(404, 'not found');
  });
  return (api: api, mock: mock);
}

Future<CommentSectionState> _pumpSection(
  WidgetTester tester, {
  int? initialCommentId,
}) async {
  // CommentSection 自身无滚动（依赖详情页外层 ScrollController），
  // 测试环境给超高视口 + SingleChildScrollView 承载，防 RenderFlex overflow
  tester.view.physicalSize = const Size(800, 10000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final key = GlobalKey<CommentSectionState>();
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: CommentSection(
          key: key,
          postId: 195,
          postAuthorUid: 1,
          myUid: null,
          onReplyTap: (_) {},
          onCountChanged: (_) {},
        ),
      ),
    ),
  ));
  // 等 loadFirst 完成
  await tester.pump(const Duration(milliseconds: 300));
  final state = key.currentState!;
  // 消息定位链路（详情页同款：首屏完成后调 scrollToComment）
  if (initialCommentId != null) {
    // 2026-12-23 定位闭环：scrollToComment 含延迟轮询（50ms×N 等行 build）——
    // FakeAsync 假时钟只随 pump 推进，内联 await 会死锁（曾挂 8 分钟）。
    // 驱动序：先发起 → pump 推进假时钟让轮询耗完 → 再收 await → 冲掉 SnackBar 定时器
    final Future<void> locating = state.scrollToComment(initialCommentId);
    await tester.pump(const Duration(seconds: 3));
    await locating;
    await tester.pump(const Duration(seconds: 5));
  }
  return state;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    // 2026-12-23 读缓存接入 CloudApi（429 缓解）：单例缓存跨 testWidgets
    // 串味会污染 mock 请求计数（B 用例缓存的 p1 命中 C 用例）→ 每用例全量失效
    CloudApi.instance.invalidateReadCache('/');
  });

  testWidgets('A. total=44/size=10：第 5 页只请求一次并到底，无 page=6',
      (tester) async {
    final (:api, :mock) = _harness();
    final state = await _pumpSection(tester);
    expect(mock.pageHits['page=1'], 1, reason: 'loadFirst 恰一次');

    // 连续触底：page2→5，4 次后到底；第 5 次调用被 _reachedEnd guard 拒绝
    for (var i = 0; i < 4; i++) {
      expect(await state.loadMore(), isTrue);
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(mock.pageHits['page=2'], 1);
    expect(mock.pageHits['page=3'], 1);
    expect(mock.pageHits['page=4'], 1);
    expect(mock.pageHits['page=5'], 1,
        reason: '末页（4 条不满页）恰请求一次——旧公式此页会被拉 50+ 次');
    expect(mock.pageHits.containsKey('page=6'), isFalse,
        reason: '到底后不再发任何请求');

    // 到底后再触底：guard 拒绝（返回 true 但不发请求）
    final hitsBefore = mock.requests;
    expect(await state.loadMore(), isTrue);
    expect(mock.requests, hitsBefore, reason: '到底后触底零请求');
  });

  testWidgets('B. 目标评论不存在：定位有界（1 loadFirst + 4 loadMore 即止）',
      (tester) async {
    final (:api, :mock) = _harness();
    // scrollToComment(99999)：数据里不存在 → 逐页拉到 _reachedEnd 自然终止
    // （replyCount 全 0 → _searchRepliesAcrossThreads 兜底遍历零请求）
    await _pumpSection(tester, initialCommentId: 99999);
    expect(mock.requests, 5,
        reason: 'loadFirst 1 + loadMore 4（page2-5 到底）= 5，有界不拉满 10 轮');
    expect(mock.pageHits['page=5'], 1);
    expect(mock.pageHits.containsKey('page=6'), isFalse,
        reason: '到底即止，不空转');
  });

  testWidgets('C. 403 注入：同一页不连发 + 退避封顶后触底不再请求',
      (tester) async {
    final (:api, :mock) = _harness();
    mock.failPages[2] = 403; // page2 起风控（12-21 uid23 场景）
    final state = await _pumpSection(tester, initialCommentId: 99999);

    expect(mock.pageHits['page=2'], 1,
        reason: '403 后立即中止定位循环——旧逻辑此处十连发 403');
    expect(mock.pageHits.containsKey('page=3'), isFalse,
        reason: '失败页不被跳过重发，也不推进');
    expect(mock.pageHits['page=1'], 1, reason: 'loadFirst 正常');

    // 退避封顶（403 一次即满）→ 后续触底零请求
    final hitsBefore = mock.requests;
    expect(await state.loadMore(), isFalse, reason: '封顶后触底返回失败');
    expect(mock.requests, hitsBefore, reason: '封顶后不再发任何请求');
  });

  /// 403/429/5xx 三种失败码行为一致（验收项 3 全覆盖）：同页恰一次、
  /// 定位中止、封顶后零请求。
  Future<void> expectFailCodeBehavior(
    WidgetTester tester,
    int statusCode,
  ) async {
    final (:api, :mock) = _harness();
    mock.failPages[2] = statusCode;
    final state = await _pumpSection(tester, initialCommentId: 99999);
    expect(mock.pageHits['page=2'], 1,
        reason: '$statusCode 后立即中止定位循环');
    expect(mock.pageHits.containsKey('page=3'), isFalse);
    final hitsBefore = mock.requests;
    expect(await state.loadMore(), isFalse);
    expect(mock.requests, hitsBefore, reason: '$statusCode 封顶后零请求');
  }

  testWidgets('E. 429 注入：同页不连发 + 封顶零请求', (tester) async {
    await expectFailCodeBehavior(tester, 429);
  });

  testWidgets('F. 5xx 注入：同页不连发 + 封顶零请求', (tester) async {
    await expectFailCodeBehavior(tester, 500);
  });

  testWidgets('G. single-flight：并发 loadMore 三连发仅一次网络请求',
      (tester) async {
    final (:api, :mock) = _harness();
    final state = await _pumpSection(tester);

    // 同一事件循环内同步发起三次（不逐个 await）——single-flight 合并为一次
    final f1 = state.loadMore();
    final f2 = state.loadMore();
    final f3 = state.loadMore();
    final results = await Future.wait([f1, f2, f3]);
    await tester.pump(const Duration(milliseconds: 50));

    expect(mock.pageHits['page=2'], 1,
        reason: 'single-flight：三连发合并为一次 page=2 请求');
    expect(results, everyElement(isTrue),
        reason: 'guard 拒绝不算失败（全部返回 true）');
  });

  testWidgets('D. 回归：正常翻页 + 服务端重复 id 注入不影响翻页 + 重复进入重拉',
      (tester) async {
    {
      final (:api, :mock) = _harness();
      // 服务端排序抖动：page2 首条复用 page1 已有的 commentId=5
      // （旧公式此场景 length 卡住 → 页码错乱；新逻辑页码只跟回执走）
      mock.dupInjection[2] = 5;
      final state = await _pumpSection(tester);
      for (var i = 0; i < 4; i++) {
        expect(await state.loadMore(), isTrue);
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(mock.pageHits['page=2'], 1);
      expect(mock.pageHits['page=3'], 1,
          reason: '重复 id 去重后页码仍按服务端回执推进');
      expect(mock.pageHits['page=5'], 1);
      expect(mock.pageHits.containsKey('page=6'), isFalse);
    }

    // 重复进入（新实例）：预热/线程状态随实例隔离；2026-12-23 读缓存（429 缓解）
    // 10s TTL 内 loadFirst 直接命中，不发网络请求（原「重拉 page1」断言随降频
    // 语义更新——越权预取防护由 0 请求更强满足；TTL 过期重拉由 read_cache ⑥ 覆盖）
    final (:api, :mock) = _harness();
    await _pumpSection(tester);
    expect(mock.requests, 0, reason: '10s TTL 内重复进入 = 缓存命中零请求（无越权预取）');
  });
}
