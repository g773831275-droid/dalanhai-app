import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:http/http.dart' as http;

import 'cloud_api.dart';

/// 查看器「保存图片到相册」服务（水印合成 + gal 入库）
///
/// 流程（每次保存全走一遍，禁止任何缓存快照）：
///   1. 下载原图（渲染 URL 已被 MediaSignCache 剥签名，ESA 直链可公开下载；
///      磁盘缓存副本被降采样到 1080px，不用缓存文件，保原画质）
///   2. 实时 GET /api/user/me 取最新昵称（不读本地 Captain 快照——
///      用户改昵称后下次保存自动跟随新昵称）
///   3. dart:ui Canvas 合成右下角水印（TextPainter 系统字体渲染，
///      支持中文；image 包位图字体不支持 CJK，不可用）
///   4. Gal.putImageBytes 存相册（相册只有带水印版，无水印原图不落盘）
///
/// 水印规则：
///   - 文本 =「大蓝海 · 最新昵称」；昵称为空（从未设置）→「大蓝海 · 船长+uid」
///     （库里无「是否改过昵称」标记，后端空串清洗为 null，与 displayName 同口径）
///   - 位置右下角，小字号半透明白 + 轻描边，深浅底图均可见，不遮主体
///   - 游客（fetchMe 失败）降级「大蓝海 · 游客」——查看器匿名态可进，保底不中断
class ImageSaveService {
  ImageSaveService._();

  /// 水印间隔号与固定前缀
  static const String _brandPrefix = '大蓝海';

  /// 下载 + 实时昵称 + 水印合成 + 存相册。
  /// 成功返回 null；失败返回用户可读的错误消息（调用方直接 Toast）。
  static Future<String?> saveWithWatermark(String url) async {
    // 1. 下载原图
    final http.Response resp;
    try {
      resp = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 20));
    } catch (_) {
      return '图片下载失败，请检查网络后重试';
    }
    if (resp.statusCode != 200 || resp.bodyBytes.isEmpty) {
      return '图片下载失败，请稍后重试';
    }

    // 2. 实时取最新昵称（失败不中断保存，降级「游客」）
    final String nickname = await _latestNickname();

    // 3. 合成水印（PNG 无损，水印小字不显压缩痕迹）
    final Uint8List watermarked;
    try {
      watermarked = await _compose(resp.bodyBytes, '$_brandPrefix · $nickname');
    } catch (_) {
      return '图片处理失败，请稍后重试';
    }

    // 4. 存相册（gal 自动在需要时请求权限；文件名前缀便于识别来源）
    try {
      await Gal.putImageBytes(
        watermarked,
        name: 'dalanhai_${DateTime.now().millisecondsSinceEpoch}',
      );
      return null;
    } on GalException catch (e) {
      switch (e.type) {
        case GalExceptionType.permissionDenied:
          return '未获得相册权限，请在系统设置中开启后重试';
        case GalExceptionType.notEnoughSpace:
          return '存储空间不足，无法保存';
        case GalExceptionType.notSupportedFormat:
          return '图片格式不受支持，保存失败';
        default:
          return '保存失败，请稍后重试';
      }
    } catch (_) {
      return '保存失败，请稍后重试';
    }
  }

  /// 实时读取当前登录用户最新昵称（禁止本地缓存快照）：
  /// 昵称非空 → 当前昵称（用户改过即最新值）；空 → 船长+uid（默认态）。
  /// fetchMe 失败（游客/网络）→「游客」保底。
  static Future<String> _latestNickname() async {
    try {
      final me = await CloudApi.instance.fetchMe();
      final String nick = me.nickname.trim();
      return nick.isNotEmpty ? nick : '船长${me.id}';
    } catch (_) {
      return '游客';
    }
  }

  /// 内存合成右下角水印：解码原图 → Canvas 画原图 → TextPainter 画水印
  /// （描边层 + 填充层双写保证深浅底可见）→ PNG 编码
  static Future<Uint8List> _compose(Uint8List src, String text) async {
    final ui.Codec codec = await ui.instantiateImageCodec(src);
    final ui.FrameInfo frame = await codec.getNextFrame();
    final ui.Image image = frame.image;
    try {
      final double w = image.width.toDouble();
      final double h = image.height.toDouble();

      // 小字号：随图宽缩放，限定范围（长图/小图都不会失真）
      final double fontSize = (w / 30).clamp(14.0, 40.0);
      final double margin = fontSize * 0.9;

      final ui.PictureRecorder recorder = ui.PictureRecorder();
      final ui.Rect full = ui.Rect.fromLTWH(0, 0, w, h);
      final ui.Canvas canvas = ui.Canvas(recorder, full);
      canvas.drawImageRect(image, full, full, ui.Paint());

      // 填充层：半透明白
      final TextPainter fill = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w600,
            color: Colors.white.withValues(alpha: 0.82),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      // 描边层：半透明深色，浅色图上勾出轮廓
      final TextPainter stroke = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w600,
            foreground: ui.Paint()
              ..style = ui.PaintingStyle.stroke
              ..strokeWidth = fontSize / 14
              ..color = Colors.black.withValues(alpha: 0.45),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      // 右下角（描边层与填充层同基线偏移各描一遍）
      final ui.Offset pos = ui.Offset(
        w - margin - fill.width,
        h - margin - fill.height,
      );
      stroke.paint(canvas, pos);
      fill.paint(canvas, pos);

      final ui.Picture picture = recorder.endRecording();
      final ui.Image out = await picture.toImage(image.width, image.height);
      final ByteData? bd =
          await out.toByteData(format: ui.ImageByteFormat.png);
      picture.dispose();
      out.dispose();
      final Uint8List bytes = bd!.buffer.asUint8List();
      return bytes;
    } finally {
      image.dispose();
      codec.dispose();
    }
  }
}
