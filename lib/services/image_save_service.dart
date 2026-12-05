import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:http/http.dart' as http;

/// 查看器「保存图片到相册」服务（水印合成 + gal 入库）
///
/// 流程：
///   1. 下载原图（渲染 URL 已被 MediaSignCache 剥签名，ESA 直链可公开下载；
///      磁盘缓存副本被降采样到 1080px，不用缓存文件，保原画质）
///   2. 用调用方传入的发帖人信息（uid + 昵称）计算水印显示名——
///      昵称由帖子列表/详情接口实时下发，禁止在查看器内 fetchMe 反推保存人
///   3. dart:ui Canvas 合成右下角水印（TextPainter 系统字体渲染，
///      支持中文；image 包位图字体不支持 CJK，不可用）
///   4. Gal.putImageBytes 存相册（相册只有带水印版，无水印原图不落盘）
///
/// 水印规则（固定溯源发帖人，与保存人无关）：
///   - 文本 =「大蓝海 · 发帖人昵称」；发帖人昵称为空（未设置）→「大蓝海 · 船长+发帖人uid」
///   - 位置右下角，小字号半透明白 + 轻描边，深浅底图均可见，不遮主体
class ImageSaveService {
  ImageSaveService._();

  /// 水印间隔号与固定前缀
  static const String _brandPrefix = '大蓝海';

  /// 下载 + 发帖人水印合成 + 存相册。
  /// [posterUid] 发帖人 uid（必填）；[posterNickname] 发帖人当前昵称（可空，
  /// 由调用方从帖子数据传入的最新值，空/全空白回退「船长+uid」）。
  /// 成功返回 null；失败返回用户可读的错误消息（调用方直接 Toast）。
  static Future<String?> saveWithWatermark(
    String url, {
    required int posterUid,
    required String? posterNickname,
  }) async {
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

    // 2. 发帖人显示名（昵称 trim 非空 → 原样；空 → 船长+uid）
    final String nick = (posterNickname ?? '').trim();
    final String displayName = nick.isNotEmpty ? nick : '船长$posterUid';

    // 3. 合成水印（PNG 无损，水印小字不显压缩痕迹）
    final Uint8List watermarked;
    try {
      watermarked =
          await _compose(resp.bodyBytes, '$_brandPrefix · $displayName');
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
