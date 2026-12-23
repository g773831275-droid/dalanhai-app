library;

/// 读接口短 TTL 缓存 + 在途合并（single-flight）单元测试（2026-12-23 429 缓解）
///
/// 背景：消息中心「评论回复」连点同帖通知 → 每次点击重发 探针+详情×2+评论全分页
/// +回复预热 ≈ 10~30 个读请求/次，快速连点撞服务端 readRiskGate 403。
/// 修复：CloudApi 对 帖子详情/评论分页/子回复分页 三族只读 GET 做
/// ① 10s TTL 缓存命中（同请求短时重复发起 ≈ 零网络请求）
/// ② 同 URL 在途 single-flight 合并
/// ③ 失败响应（403/404/401）一律不缓存、下次重发
/// ④ 写操作（createComment/toggleLike/deletePost）主动失效对应键
///
/// 驱动方式：httpClientOverride 注入计数假客户端（纯 Dart 非测试绑定，
/// Future.delayed 走真实时钟，无 FakeAsync 死锁问题）。
import 'dart:async';
import 'dart:convert';

import 'package:dalanhai_app/services/cloud_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

class _CountingClient extends http.BaseClient {
  int calls = 0;
  final Map<String, int> perUrl = <String, int>{};
  int latencyMs;
  final int failStatus; // 0 = 全部成功；>0 = 对 GET /api/post/195 返回该状态码

  _CountingClient({this.latencyMs = 30, this.failStatus = 0});

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    calls++;
    perUrl[request.url.toString()] = (perUrl[request.url.toString()] ?? 0) + 1;
    final bool failing =
        failStatus > 0 && request.url.path == '/api/post/195';
    await Future<void>.delayed(Duration(milliseconds: latencyMs));
    final int status = failing ? failStatus : 200;
    final Map<String, dynamic> envelope = status == 200
        ? <String, dynamic>{'code': 0, 'msg': 'success', 'data': _payloadFor(request.url.path)}
        : <String, dynamic>{'code': status, 'msg': '请求过于频繁，请 42 秒后再试'};
    final List<int> body = utf8.encode(jsonEncode(envelope));
    return http.StreamedResponse(
      Stream<List<int>>.value(body),
      status,
      headers: <String, String>{
        'content-type': 'application/json; charset=utf-8',
        if (failing) 'retry-after': '42',
      },
    );
  }

  /// 按 endpoint 出形状（各 fromJson 必填字段齐全）
  Map<String, dynamic> _payloadFor(String path) {
    if (path.endsWith('/comments')) {
      return <String, dynamic>{'total': 0, 'page': 1, 'size': 10, 'list': <dynamic>[]};
    }
    if (path.endsWith('/comment')) {
      return <String, dynamic>{
        'comment': <String, dynamic>{
          'commentId': 999,
          'author': <String, dynamic>{'uid': 1},
          'content': 'test',
          'createdAt': '',
        },
        'commentCount': 1,
      };
    }
    return <String, dynamic>{
      'postId': 195,
      'type': 'text',
      'content': 'hi',
      'author': <String, dynamic>{'uid': 1},
      'coverKeys': <dynamic>[],
      'tags': <dynamic>[],
      'likeCount': 0,
      'liked': false,
      'commentCount': 0,
      'createdAt': '',
    };
  }
}

CloudApi _apiWith(_CountingClient client) {
  final CloudApi api = CloudApi.instance;
  api.configure(baseUrl: 'https://api.test.local', token: 't');
  api.httpClientOverride = client;
  return api;
}

void main() {
  setUp(() {
    // CloudApi 是单例：每用例换新假客户端，读缓存跨用例串味 → 全量失效兜底
    CloudApi.instance.invalidateReadCache('/');
  });

  test('① TTL 内重复拉详情只发一次网络请求（连点同帖通知第 2 次起零请求）', () async {
    final _CountingClient client = _CountingClient();
    final CloudApi api = _apiWith(client);
    await api.fetchPostDetail(195);
    await api.fetchPostDetail(195);
    await api.fetchPostDetail(195);
    expect(client.calls, 1, reason: '10s TTL 内 3 次详情 = 1 次网络请求');
  });

  test('② 并发同 URL single-flight：两路详情共享同一次在途请求', () async {
    final _CountingClient client = _CountingClient(latencyMs: 80);
    final CloudApi api = _apiWith(client);
    final List<Future<dynamic>> fs = <Future<dynamic>>[
      api.fetchPostDetail(195),
      api.fetchPostDetail(195),
    ];
    await Future.wait(fs);
    expect(client.calls, 1, reason: '在途合并：并发双拉只发一次');
  });

  test('③ 失败响应不进缓存：403 后下次重发（风控语义不进缓存）', () async {
    final _CountingClient client = _CountingClient(failStatus: 403);
    final CloudApi api = _apiWith(client);
    await expectLater(api.fetchPostDetail(195), throwsA(isA<ApiException>()));
    await expectLater(api.fetchPostDetail(195), throwsA(isA<ApiException>()));
    expect(client.calls, 2, reason: '403 不缓存：每次点击都真实重发');
  });

  test('④ 不同查询参数是不同键（评论分页 page=1/2 互不命中）', () async {
    final _CountingClient client = _CountingClient();
    final CloudApi api = _apiWith(client);
    await api.fetchComments(195, page: 1);
    await api.fetchComments(195, page: 2);
    expect(client.calls, 2, reason: 'page 不同 = 不同键，各发一次');
    await api.fetchComments(195, page: 1);
    expect(client.calls, 2, reason: '同参数命中 TTL 缓存');
  });

  test('⑤ createComment 失效该帖详情+评论缓存（写后口径不回旧值）', () async {
    final _CountingClient client = _CountingClient();
    final CloudApi api = _apiWith(client);
    await api.fetchPostDetail(195);
    // createComment 走 POST /api/posts/195/comment
    await api.createComment(195, 'test');
    await api.fetchPostDetail(195);
    expect(
        client.perUrl.entries
            .where((e) => e.key == 'https://api.test.local/api/post/195')
            .map((e) => e.value)
            .first,
        2,
        reason: '写后失效：详情重新拉取，不读 10s 内旧缓存');
  });

  test('⑥ TTL 过期后重新拉取（缓存有时效，不死缓存）', () async {
    final _CountingClient client = _CountingClient();
    final CloudApi api = _apiWith(client);
    await api.fetchPostDetail(195);
    await Future<void>.delayed(const Duration(seconds: 10, milliseconds: 50));
    await api.fetchPostDetail(195);
    expect(client.calls, 2, reason: 'TTL 过期重发（总测试时长 ~10.5s）');
  });
}
