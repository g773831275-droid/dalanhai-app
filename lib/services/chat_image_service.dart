import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_image_compress/flutter_image_compress.dart';

import 'cloud_api.dart';

/// v2.9.16 群聊图片压缩（先审后发，branch 统一 q80）：
///
/// - 所有群图统一高质量分支：长边 ≤1080px，JPEG q80 起，硬封顶 200KB，
///   content.branch 统一落 "screenshot"（不再按来源区分 photo/screenshot）
/// - 缩略图：长边 ≤300px、q60（15–30KB 目标，服务端硬闸门 50KB）
/// - 超封顶时逐级降 quality（步长 10）重压，到下限仍超则接受当前结果
///   （服务端 200KB 硬闸门兜底拒收，客户端气泡转失败态）
class ChatImagePrepared {
  const ChatImagePrepared({
    required this.jpg,
    required this.thumb,
    required this.width,
    required this.height,
    required this.branch,
  });

  final Uint8List jpg; // 原图压缩产物（服务端审核用 + 全屏查看器）
  final Uint8List thumb; // 缩略图（气泡渲染）
  final int width; // 压缩后宽
  final int height; // 压缩后高
  final String branch; // 统一 'screenshot'
}

class ChatImageService {
  ChatImageService._();

  static final ChatImageService instance = ChatImageService._();

  static const int _longEdge = 1080;
  static const int _thumbLongEdge = 300;
  static const int _qStart = 80;
  static const int _qFloor = 60;
  static const int _maxBytes = 200 * 1024;
  static const int _thumbQ = 60;

  Future<ChatImagePrepared> prepare(Uint8List raw) async {
    // 原图尺寸（压缩目标按长边计算：flutter_image_compress 的 minWidth/minHeight
    // 是「两维都不低于」语义，竖图只按宽约束会导致长边仍超标 → 服务端 1080 硬闸门拒绝）
    final ui.Codec srcCodec = await ui.instantiateImageCodec(raw);
    final ui.FrameInfo srcFrame = await srcCodec.getNextFrame();
    final int srcW = srcFrame.image.width;
    final int srcH = srcFrame.image.height;
    srcFrame.image.dispose();

    // 原图：长边 1080 q80，超 200KB 逐级降 q
    Uint8List jpg = await _compress(raw, srcW, srcH, _longEdge, _qStart);
    int q = _qStart;
    while (jpg.length > _maxBytes && q > _qFloor) {
      q -= 10;
      jpg = await _compress(raw, srcW, srcH, _longEdge, q);
    }
    // 压缩产物实际尺寸（w/h 随消息下发，气泡按真实比例渲染）
    final ui.Codec codec = await ui.instantiateImageCodec(jpg);
    final ui.FrameInfo frame = await codec.getNextFrame();
    final int w = frame.image.width;
    final int h = frame.image.height;
    frame.image.dispose();

    // 缩略图：长边 300 q60，超 45KB 逐级降 q（服务端硬闸门 50KB）
    int tq = _thumbQ;
    Uint8List thumb = await _compress(raw, srcW, srcH, _thumbLongEdge, tq);
    while (thumb.length > 45 * 1024 && tq > 30) {
      tq -= 10;
      thumb = await _compress(raw, srcW, srcH, _thumbLongEdge, tq);
    }

    return ChatImagePrepared(
      jpg: jpg,
      thumb: thumb,
      width: w,
      height: h,
      branch: 'screenshot', // v2.9.16 统一 q80 分支（拍板决策 a）
    );
  }

  /// 上传原图 + 缩略图（chat/ 前缀直传），返回发送所需的 key 对。
  /// 缩略图不声明宽高（服务端 scope=thumb 只校验 size 硬闸门）。
  Future<({String key, String thumbKey})> upload(ChatImagePrepared p) async {
    final api = CloudApi.instance;
    final key = await api.uploadImage(p.jpg,
        ext: 'jpg', type: 'chat', width: p.width, height: p.height);
    final thumbKey =
        await api.uploadImage(p.thumb, ext: 'jpg', type: 'chat', scope: 'thumb');
    return (key: key, thumbKey: thumbKey);
  }

  /// 压缩到目标长边 ≤[longEdge]：按原图方向换算 flutter_image_compress 的
  /// minWidth/minHeight（其语义是「两维都不低于该值」，等比 scale = 目标值/原值），
  /// 原图不超长边时不放大
  Future<Uint8List> _compress(
      Uint8List raw, int srcW, int srcH, int longEdge, int quality) async {
    final int srcLong = srcW > srcH ? srcW : srcH;
    final double scale = srcLong > longEdge ? longEdge / srcLong : 1.0;
    final int mw = scale < 1 ? (srcW * scale).floor() : srcW;
    final int mh = scale < 1 ? (srcH * scale).floor() : srcH;
    final out = await FlutterImageCompress.compressWithList(
      raw,
      minWidth: mw,
      minHeight: mh,
      quality: quality,
      format: CompressFormat.jpeg,
      keepExif: false,
    );
    return out;
  }
}
