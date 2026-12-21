/// 登录长期保持（2026-12-21）核心机制测试：
///   1. 401 静默刷新 → 原请求重放一次成功
///   2. 并发 401 single-flight：/api/refresh 只打一次
///   3. refresh 会话真死（401）→ 原 401 抛出（引导重登）
///   4. 弱网（刷新网络异常）→ 抛网络异常而非 401（不误踢登出）
///   5. 无 refreshToken → 原样抛 401，刷新端点零调用
///   6. 登录类豁免端点 401 → 不刷新且业务 msg 透传
///   7. 刷新成功后重放仍 401 → 抛 401 且不二次刷新
///   8. SessionStore：空串/null 不覆盖已存 refreshToken；有效值正常覆盖
///   9. refreshTokenProvider 注入后跟随 saveSession 更新
import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dalanhai_app/services/cloud_api.dart';
import 'package:dalanhai_app/services/session_store.dart';

void main() {
  const oldToken = 'old-access';
  const oldRt = 'old-refresh';
  const newToken = 'new-access';
  const newRt = 'new-refresh';

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    CloudApi.instance
      ..configure(baseUrl: 'https://mock.cloud', token: oldToken)
      ..httpClientOverride = null;
    CloudApi.onAuthenticated = null;
    CloudApi.refreshTokenProvider = null;
  });

  tearDown(() {
    CloudApi.instance.httpClientOverride = null;
    CloudApi.instance.configure(baseUrl: '');
    CloudApi.instance.token = null;
    CloudApi.onAuthenticated = null;
    CloudApi.refreshTokenProvider = null;
  });

  /// 构造注入客户端：记录请求路径序列，按 [script] 中的响应器依次应答。
  /// refreshDone 计数器供 single-flight 断言。
  ({MockClient client, List<String> paths, List<int> refreshCalls}) mockHttp(
    http.Response Function(List<String> paths, int refreshCalls, http.Request req)
        responder,
  ) {
    final paths = <String>[];
    final refreshCalls = <int>[];
    final client = MockClient((req) async {
      paths.add(req.url.path);
      if (req.url.path == '/api/refresh') refreshCalls.add(1);
      final r = responder(paths, refreshCalls.length, req);
      return r;
    });
    CloudApi.instance.httpClientOverride = client;
    return (client: client, paths: paths, refreshCalls: refreshCalls);
  }

  http.Response ok(dynamic data) => http.Response(
      jsonEncode({'code': 0, 'msg': 'ok', 'data': data}), 200,
      headers: {'content-type': 'application/json'});

  http.Response err401(String msg) => http.Response(
      jsonEncode({'code': -1, 'msg': msg, 'data': null}), 401,
      headers: {'content-type': 'application/json'});

  test('1. 401 → 静默刷新 → 原请求重放成功，refresh 只打一次', () async {
    final m = mockHttp((paths, refreshCalls, req) {
      if (req.url.path == '/api/user/me') {
        // 首次 401（旧 token），重放（新 token）成功
        return refreshCalls == 0
            ? err401('登录已失效，请重新登录')
            : ok({'id': 1, 'nickname': '船长'});
      }
      if (req.url.path == '/api/refresh') {
        return ok({'token': newToken, 'refreshToken': newRt, 'user': {}});
      }
      return err401('unexpected');
    });
    CloudApi.refreshTokenProvider = () async => oldRt;
    String? savedToken;
    String? savedRt;
    CloudApi.onAuthenticated = (t, rt) async {
      savedToken = t;
      savedRt = rt;
      // 对齐 SessionStore.saveSession 真实语义：持久化 + configure 即时生效
      CloudApi.instance.configure(baseUrl: 'https://mock.cloud', token: t);
    };

    final captain = await CloudApi.instance.fetchMe();
    expect(captain.id, 1); // 重放成功拿到数据
    expect(m.refreshCalls.length, 1); // single-flight：只刷一次
    expect(savedToken, newToken);
    expect(savedRt, newRt);
    expect(CloudApi.instance.token, newToken); // 即时生效，后续请求带新 token
    expect(m.paths, ['/api/user/me', '/api/refresh', '/api/user/me']); // 重放
  });

  test('2. 并发 401 → single-flight，refresh 只打一次，双方都重放成功', () async {
    final m = mockHttp((paths, refreshCalls, req) {
      if (req.url.path == '/api/user/me') {
        return refreshCalls == 0 ? err401('登录已失效') : ok({'id': 1});
      }
      if (req.url.path == '/api/refresh') {
        // 模拟轮换：并发重放期间 refresh 已完成
        return ok({'token': newToken, 'refreshToken': newRt, 'user': {}});
      }
      return err401('unexpected');
    });
    CloudApi.refreshTokenProvider = () async => oldRt;
    CloudApi.onAuthenticated = (t, rt) async {};

    final results = await Future.wait([
      CloudApi.instance.fetchMe(),
      CloudApi.instance.fetchMe(),
    ]);
    expect(results.length, 2);
    expect(m.refreshCalls.length, 1); // 并发去重：两次 401 只刷新一次
  });

  test('3. refresh 会话真死（401）→ 原请求抛 401，不重放', () async {
    final m = mockHttp((paths, refreshCalls, req) {
      if (req.url.path == '/api/refresh') return err401('登录已过期，请重新登录');
      if (req.url.path == '/api/user/me') return err401('登录已失效，请重新登录');
      return err401('unexpected');
    });
    CloudApi.refreshTokenProvider = () async => oldRt;

    await expectLater(
      CloudApi.instance.fetchMe(),
      throwsA(isA<ApiException>()
          .having((e) => e.code, 'code', 401)
          .having((e) => e.message, 'msg', '登录已失效，请重新登录')),
    );
    expect(m.refreshCalls.length, 1);
    expect(m.paths.where((p) => p == '/api/user/me').length, 1); // 未重放
  });

  test('4. 弱网：刷新网络异常 → 抛网络异常（code!=401），不误踢', () async {
    final m = mockHttp((paths, refreshCalls, req) {
      if (req.url.path == '/api/refresh') {
        return http.Response('{"code":-1,"msg":"网络不可用","data":null}', 502,
            headers: {'content-type': 'application/json; charset=utf-8'});
      }
      if (req.url.path == '/api/user/me') return err401('登录已失效，请重新登录');
      return err401('unexpected');
    });
    CloudApi.refreshTokenProvider = () async => oldRt;

    // 502 → _send 抛 ApiException(code=502)；刷新层原样上抛，调用方拿到的
    // 不是 401 → UI 不会登出（弱网不误踢）
    await expectLater(
      CloudApi.instance.fetchMe(),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', isNot(401))),
    );
    expect(m.refreshCalls.length, 1);
  });

  test('5. 无 refreshToken → 原样抛 401，刷新端点零调用', () async {
    final m = mockHttp((paths, refreshCalls, req) {
      if (req.url.path == '/api/user/me') return err401('登录已失效，请重新登录');
      return err401('unexpected');
    });
    CloudApi.refreshTokenProvider = () async => null; // 本地无凭据（老用户现状）

    await expectLater(
      CloudApi.instance.fetchMe(),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 401)),
    );
    expect(m.refreshCalls.length, 0);
  });

  test('6. 登录豁免端点 401 → 不刷新且业务 msg 透传（不吞「账号或密码错误」）', () async {
    final m = mockHttp((paths, refreshCalls, req) {
      if (req.url.path == '/api/login') return err401('账号或密码错误');
      return err401('unexpected');
    });
    CloudApi.refreshTokenProvider = () async => oldRt; // 即使有凭据也不刷

    await expectLater(
      CloudApi.instance.loginByPassword('u', 'p'),
      throwsA(isA<ApiException>()
          .having((e) => e.code, 'code', 401)
          .having((e) => e.message, 'msg', '账号或密码错误')),
    );
    expect(m.refreshCalls.length, 0); // 豁免端点不触发刷新
    expect(m.paths.contains('/api/refresh'), isFalse);
  });

  test('7. 刷新成功但重放仍 401 → 抛 401 且不二次刷新', () async {
    final m = mockHttp((paths, refreshCalls, req) {
      if (req.url.path == '/api/user/me') return err401('登录已失效，请重新登录');
      if (req.url.path == '/api/refresh') {
        return ok({'token': newToken, 'refreshToken': newRt, 'user': {}});
      }
      return err401('unexpected');
    });
    CloudApi.refreshTokenProvider = () async => oldRt;
    CloudApi.onAuthenticated = (t, rt) async {};

    await expectLater(
      CloudApi.instance.fetchMe(),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 401)),
    );
    expect(m.refreshCalls.length, 1); // 重放 401 不再触发二次刷新（防循环）
  });

  test('8. SessionStore.saveSession：空串/null 不覆盖已存 refreshToken', () async {
    SharedPreferences.setMockInitialValues({'dalanhai_api_refresh': 'KEEP_ME'});
    final store = SessionStore.instance;
    await store.restore();

    // 空串登录（后端未补字段的老响应）→ 不覆盖
    await store.saveSession('t1', refreshToken: '');
    final sp1 = await SharedPreferences.getInstance();
    expect(sp1.getString('dalanhai_api_refresh'), 'KEEP_ME');
    expect(store.refreshToken, 'KEEP_ME');

    // null 同口径
    await store.saveSession('t2');
    final sp2 = await SharedPreferences.getInstance();
    expect(sp2.getString('dalanhai_api_refresh'), 'KEEP_ME');

    // 有效新值 → 正常覆盖
    await store.saveSession('t3', refreshToken: 'RT_NEW');
    final sp3 = await SharedPreferences.getInstance();
    expect(sp3.getString('dalanhai_api_refresh'), 'RT_NEW');
    expect(store.refreshToken, 'RT_NEW');
  });

  test('9. refreshTokenProvider 注入后跟随 saveSession/clear 实时取值', () async {
    SharedPreferences.setMockInitialValues({});
    final store = SessionStore.instance;
    await store.restore(); // 注入 provider

    await store.saveSession('tk', refreshToken: 'RT_A');
    expect(await CloudApi.refreshTokenProvider!(), 'RT_A');
    await store.saveSession('tk2', refreshToken: 'RT_B');
    expect(await CloudApi.refreshTokenProvider!(), 'RT_B'); // 闭包读实例字段
    await store.clear();
    expect(await CloudApi.refreshTokenProvider!(), isNull); // 登出后无可续期凭据
  });
}
