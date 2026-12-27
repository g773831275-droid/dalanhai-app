import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:gal/gal.dart';

import '../services/cloud_models.dart';
import '../services/media_sign_cache.dart';
import '../theme/colors.dart';
import '../widgets/alert_toast.dart';
import '../widgets/net_image.dart';

/// 航海日志帖子分享图预览页（v3.x）
///
/// 垂直布局顺序（需求文字定义，不可调整）：
/// 1. 顶部：帖子预览图 / 视频封面图（加载失败 → 默认占位）
/// 2. 中间：帖子标题、作者名称、帖子简介（超长截断）
/// 3. 固定文案区（一字不改）：
///    下载"大蓝海"
///    苹果用户前往 App Store，安卓与鸿蒙用户访问官网 idalanhai.top
///    官方 Q 群：832335626，获取最新安装包
/// 4. 页面底部操作区（不入分享图）：保存到相册、分享给好友
///
/// 实现方式：分享卡片 = RepaintBoundary 内的真实 widget，所见即所得；
/// 保存时离屏渲染为 PNG（宽 1080px，多机型等比放大不糊）。
/// 不生成二维码；无第三方分享 SDK。
class ShareImagePreviewPage extends StatefulWidget {
  const ShareImagePreviewPage({super.key, required this.post});

  final CloudPost post;

  @override
  State<ShareImagePreviewPage> createState() => _ShareImagePreviewPageState();
}

class _ShareImagePreviewPageState extends State<ShareImagePreviewPage> {
  final GlobalKey _boundaryKey = GlobalKey();
  bool _saving = false;
  /// 标题 = 正文首行（≤24 字截断）；无首行时回退「船长{uid} 的航海日志」
  String get _title {
    final first =
        widget.post.content.split('\n').firstWhere((l) => l.trim().isNotEmpty, orElse: () => '');
    final t = first.trim();
    if (t.isEmpty) return '船长${widget.post.author.uid}的航海日志';
    return t.length > 24 ? '${t.substring(0, 24)}…' : t;
  }

  /// 简介 = 去掉标题行后的剩余正文（≤4 行，超长省略）
  String get _excerpt {
    final lines = widget.post.content.split('\n');
    final rest = lines.length > 1 ? lines.skip(1).join(' ').trim() : '';
    final s = rest.isEmpty ? widget.post.content.trim() : rest;
    return s.length > 80 ? '${s.substring(0, 80)}…' : s;
  }

  /// 保存到相册：等图片就绪 → 离屏渲染 → Gal 入库（权限拒绝有明确提示）
  Future<void> _saveToGallery() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final boundary = _boundaryKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) throw StateError('boundary missing');
      // 等一帧确保占位/图片布局稳定；网络图由页面加载态兜底
      await WidgetsBinding.instance.endOfFrame;
      final ui.Image image = await boundary.toImage(pixelRatio: _pixelRatio(boundary));
      final ByteData? data =
          await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (data == null) throw StateError('encode failed');
      await Gal.putImageBytes(data.buffer.asUint8List(), album: '大蓝海');
      if (mounted) showSuccessToast(context, '已保存到相册');
    } on GalException catch (e) {
      if (mounted) {
        showAlertToast(context, e.type == GalExceptionType.permissionDenied
            ? '保存失败，请检查相册权限'
            : e.type == GalExceptionType.notEnoughSpace
                ? '存储空间不足，无法保存'
                : '保存失败，请稍后重试');
      }
    } catch (_) {
      if (mounted) showAlertToast(context, '分享图生成失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// 输出宽 1080px 的等比放大系数（分享图清晰度基准）
  double _pixelRatio(RenderRepaintBoundary boundary) {
    final w = boundary.size.width;
    if (w <= 0) return 3.0;
    return (1080 / w).clamp(1.0, 4.0);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.abyss,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        iconTheme: const IconThemeData(color: AppColors.textPrimary),
        title: const Text('分享图预览',
            style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w700)),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: RepaintBoundary(
                    key: _boundaryKey,
                    child: _ShareCard(post: widget.post, title: _title, excerpt: _excerpt),
                  ),
                ),
              ),
            ),
            // 底部操作按钮区（不属于分享图内容）
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: _bottomButton(
                      label: '保存到相册',
                      icon: Icons.download_outlined,
                      onTap: _saveToGallery,
                      busy: _saving,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _bottomButton(
                      label: '分享给好友',
                      icon: Icons.ios_share,
                      onTap: () => showSuccessToast(
                          context, '请先保存到相册，再通过微信/QQ 选择图片发送'),
                      busy: false,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bottomButton({
    required String label,
    required IconData icon,
    required VoidCallback onTap,
    required bool busy,
  }) {
    return Material(
      color: AppColors.gold,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: busy ? null : onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 46,
          alignment: Alignment.center,
          child: busy
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: AppColors.abyss),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 18, color: AppColors.abyss),
                    const SizedBox(width: 8),
                    Text(label,
                        style: const TextStyle(
                            color: AppColors.abyss,
                            fontSize: 15,
                            fontWeight: FontWeight.w800)),
                  ],
                ),
        ),
      ),
    );
  }
}

/// 分享卡片本体（= 将被渲染为图片的全部内容）
class _ShareCard extends StatefulWidget {
  const _ShareCard({required this.post, required this.title, required this.excerpt});

  final CloudPost post;
  final String title;
  final String excerpt;

  @override
  State<_ShareCard> createState() => _ShareCardState();
}

class _ShareCardState extends State<_ShareCard> {
  String? _mediaUrl;

  @override
  void initState() {
    super.initState();
    _resolveMedia();
  }

  /// 帖子首图 / 视频封面：走既有 media/sign 链路取签名 URL；
  /// 无媒体或取签名失败 → 占位（不崩溃）
  Future<void> _resolveMedia() async {
    if (widget.post.coverKeys.isEmpty) return;
    try {
      final url = await MediaSignCache.instance
          .urlFor(widget.post.postId)
          .timeout(const Duration(seconds: 15));
      if (!mounted) return;
      setState(() => _mediaUrl = url);
    } catch (_) {
      // 取签名失败 → 保持占位（App 图标），不崩溃
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 320,
      decoration: BoxDecoration(
        color: AppColors.cardSolid,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.cardBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // 1. 顶部媒体区（图/视频封面；失败或无媒体 → 默认占位）
          AspectRatio(
            aspectRatio: 4 / 3,
            child: _mediaUrl == null
                ? _placeholder()
                : PostNetworkImage(
                    url: _mediaUrl!,
                    fit: BoxFit.cover,
                    width: double.infinity,
                    errorWidget: _placeholder(),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 2a. 标题（超长截断）
                Text(widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        height: 1.3)),
                const SizedBox(height: 6),
                // 2b. 作者名称
                Row(
                  children: [
                    const Icon(Icons.sailing, size: 14, color: AppColors.gold),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        '${widget.post.author.nickname.trim().isNotEmpty ? widget.post.author.nickname : '船长${widget.post.author.uid}'} · 航海日志',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: AppColors.gold, fontSize: 12),
                      ),
                    ),
                  ],
                ),
                // 2c. 简介（超长自动截断）
                if (widget.excerpt.isNotEmpty &&
                    widget.excerpt != widget.title) ...[
                  const SizedBox(height: 6),
                  Text(widget.excerpt,
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12.5,
                          height: 1.5)),
                ],
                const SizedBox(height: 12),
                // 3. 固定文案区（需求硬编码，一字不改）
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.cardBorder),
                  ),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('下载"大蓝海"',
                          style: TextStyle(
                              color: AppColors.gold,
                              fontSize: 13,
                              fontWeight: FontWeight.w800)),
                      SizedBox(height: 4),
                      Text(
                          '苹果用户前往 App Store，安卓与鸿蒙用户访问官网 idalanhai.top',
                          style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 11,
                              height: 1.5)),
                      SizedBox(height: 2),
                      Text('官方 Q 群：832335626，获取最新安装包',
                          style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 11,
                              height: 1.5)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 默认占位图：无媒体/加载失败 → 大蓝海 App 图标（品牌占位，2026-12-27 用户定版）
  Widget _placeholder() {
    return Container(
      color: AppColors.card,
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Image.asset('assets/images/icon.png',
                width: 72, height: 72, fit: BoxFit.cover),
          ),
          const SizedBox(height: 10),
          const Text('大蓝海 · GRAND BLUE',
              style: TextStyle(
                  color: AppColors.textHint,
                  fontSize: 12,
                  letterSpacing: 1.5)),
        ],
      ),
    );
  }
}
