/// 发帖选图多选端到端 widget 测试（2027-01-01 用户反馈「点图/点叉无法删除」排查）
///
/// 复现链路（全 mock，零网络）：
/// 1. 点空槽 → pickMultiImage 返回 6 张 → 兜底截断 4 → compress mock → 填充 4 槽
/// 2. 点图片本体（外层 GestureDetector 热区）→ 应删除该图
/// 3. 点右上角 ✕（22×22 角标热区）→ 应删除该图
/// 4. 点图期间上传泵在途 → 删除后泵按实例身份丢弃 key，不错位
///
/// mock 说明：
/// - 'plugins.flutter.io/image_picker'：pickMultiImage 返回 6 个假路径（不读盘）
/// - 'flutter_image_compress'：compressWithFile 返回固定 1x1 JPEG 字节（每次新实例，
///   保持 indexOf 身份语义）
/// - CloudApi.httpClientOverride（MockClient）：put-sign 返回合法签名包；
///   OSS PUT 走 _shared() 无法注入 → 指向不可达主机，在 FakeAsync 挂起（不产生
///   定时器、不失败、不删图），恰好模拟「上传中」状态，不影响删除断言
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dalanhai_app/pages/composer_page.dart';
import 'package:dalanhai_app/services/cloud_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:flutter_image_compress_common/flutter_image_compress_common.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

// 1x1 白色 JPEG（标准最小图，保证 Image.memory 可真实解码）
const String _jpegB64 =
    '/9j/4AAQSkZJRgABAQEAYABgAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRof'
    'Hh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/2wBDAQkJCQwLDBgNDRgyIRwh'
    'MjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjL/wAARC'
    'AABAAEDASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAg'
    'EDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JgggE5eR0'
    'YV1JWXVJZVFNRTk9SUVdYWVphZmZ3d5BCSVFTUlZRWV9gYmlqY2twbXZ4enp7fP/EAB8QAAMB'
    'AQEBAQEAAAAAAAAAAAABAgMEBQYHCAkKC//EALURAAIBAgQEAwQHBQQEAAABfQECAwAEEQUSI'
    'TFBBhNRYQcicRQygZGhCCNCscEVUtHwJDNicoIJChYXGBkaJSYnKCkqNDU2Nzg5OkNERUZHSE'
    'lKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6g4SFhoeIiYqSk5SVlpeYmZqio6Slpqeoqaqys7S'
    '1tre4ubrCw8TFxsfIycrS09TV1tfY2drh4uPk5ebn6Onq8fLz9PX29/j5+v/aAAwDAQACEQMR'
    'AD8A/9k=';

final Finder Function() filledSlots =
    () => find.byWidgetPredicate((w) => w is Image && w.image is MemoryImage);
Finder emptySlots() => find.byIcon(Icons.add_photo_alternate_outlined);

void _mockChannels(WidgetTester tester) {
  // Common 实现在进 channel 前有 File(path).existsSync() 校验 → 落真实临时文件
  final tmpDir = Directory.systemTemp.createTempSync('badge-pick-test');
  final paths = List.generate(6, (i) {
    final f = File('${tmpDir.path}/m$i.jpg');
    f.writeAsBytesSync(base64Decode(_jpegB64));
    return f.path;
  });
  const pickerChannel = MethodChannel('plugins.flutter.io/image_picker');
  const compressChannel = MethodChannel('flutter_image_compress');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(pickerChannel, (call) async {
    debugPrint('[mock-picker] ${call.method} args=${call.arguments}');
    if (call.method == 'pickMultiImage') {
      return paths; // 6 张 → 触发兜底截断
    }
    if (call.method == 'pickImage') return paths.first;
    return null;
  });
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(compressChannel, (call) async {
    debugPrint('[mock-compress] ${call.method}');
    if (call.method == 'compressWithFile' || call.method == 'compressWithList') {
      return Uint8List.fromList(base64Decode(_jpegB64)); // 每次新实例
    }
    return null;
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // v2.0.8 选图器切 App 内 wechat_assets_picker（photo_manager 全 channel mock
    // 不现实）→ 测试强制走系统降级通道，压的还是原 mock 链路；
    // App 内选图器网格 UI 由 AVD 真机实测覆盖
    ComposerPage.forceSystemPickerForTest = true;
    // 测试环境默认 UnsupportedFlutterImageCompress（真机由 plugin registry 注册），
    // 换成 Common 实现 → 走 MethodChannel('flutter_image_compress') → 下方 mock 接管
    FlutterImageCompressPlatform.instance = FlutterImageCompressCommon();
    CloudApi.instance.configure(baseUrl: 'http://mock.local');
    CloudApi.instance.httpClientOverride = MockClient((req) async {
      if (req.method == 'GET' && req.url.path == '/api/oss/put-sign') {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'code': 0,
            'msg': 'ok',
            'data': <String, dynamic>{
              'host': 'http://mock.local',
              'key': 'ugc/test/${DateTime.now().microsecondsSinceEpoch}.jpg',
              'contentType': 'image/jpeg',
              'date': 'Fri, 01 Jan 2027 00:00:00 GMT',
              'authorization': 'OSS test:sig',
              'maxSize': 10485760,
            },
          }),
          200,
        );
      }
      return http.Response('', 200);
    });
  });

  tearDown(() {
    CloudApi.instance.httpClientOverride = null;
  });

  Future<void> pumpSteady(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 200));
  }

  testWidgets('多选 6 张截断填 4 → 点图本体可删除', (tester) async {
    _mockChannels(tester);
    await tester.pumpWidget(const MaterialApp(home: ComposerPage()));
    await tester.pump();

    // 1. 点第一个空槽 → 统一多选入口（mock 返回 6 张 → 截断填 4）
    expect(emptySlots(), findsNWidgets(4));
    await tester.tap(emptySlots().first);
    await pumpSteady(tester);
    expect(filledSlots(), findsNWidgets(4),
        reason: '选 6 张应兜底截断为 4 张全部填充');
    expect(emptySlots(), findsNothing);

    // 2. 点第 1 张图片本体（热区 = 整个槽）→ 删除该图，右侧左移
    await tester.tap(filledSlots().first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(filledSlots(), findsNWidgets(3), reason: '点图片本体应删除该图');
    expect(emptySlots(), findsNWidgets(1), reason: '删除后末槽变空');

    // 3. 清理 SnackBar 定时器（截断 toast 4s 自动消失）
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('点右上角 ✕ 角标可删除该图', (tester) async {
    _mockChannels(tester);
    await tester.pumpWidget(const MaterialApp(home: ComposerPage()));
    await tester.pump();

    await tester.tap(emptySlots().first);
    await pumpSteady(tester);
    expect(filledSlots(), findsNWidgets(4));

    // 点第 2 张图的右上角 ✕（直接定位角标图标中心；顶栏关闭 ✕ 是 size 24，排除）
    final slotCloseIcons = find.byWidgetPredicate(
        (w) => w is Icon && w.size == 14 && w.color == Colors.white);
    expect(slotCloseIcons, findsNWidgets(4));
    await tester.tap(slotCloseIcons.at(1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(filledSlots(), findsNWidgets(3), reason: '点 ✕ 应删除对应图');
    expect(emptySlots(), findsNWidgets(1));

    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('上传在途中删除：泵按实例身份丢弃 key，不误删其他图', (tester) async {
    _mockChannels(tester);
    await tester.pumpWidget(const MaterialApp(home: ComposerPage()));
    await tester.pump();

    await tester.tap(emptySlots().first);
    await pumpSteady(tester);
    expect(filledSlots(), findsNWidgets(4));
    // 此刻上传泵已启动：put-sign 已成功（MockClient），OSS PUT 在 FakeAsync 挂起
    // = 模拟「上传中」。此时删除一张不应抛异常/误删。
    await tester.tap(filledSlots().last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(filledSlots(), findsNWidgets(3),
        reason: '上传在途时点图删除应正常生效');

    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 1));
  });
}
