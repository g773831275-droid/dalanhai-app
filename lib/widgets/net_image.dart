import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../theme/colors.dart';

/// 网络图片磁盘缓存 + 按显示尺寸降采样统一组件（v2.9.14 港口滑动重复加载修复）
///
/// 缓存命中顺序：内存（ImageCache LRU）→ 磁盘（cache_manager LRU + TTL
/// 自然淘汰）→ 网络。滑出视口被内存缓存淘汰后，滑回直接读磁盘，不再重下。
///
/// cacheKey 约定：直接用传入 url。
/// ⚠️ 本链路 URL 已由 MediaSignCache._mapRenderUrl 剥离全部签名 query
/// （OSSAccessKeyId/Expires/Signature），形态恒为
/// `https://img.idalanhai.com/<path>` —— 不随 900s token 轮换变化，
/// 无需再二次去签名。若未来有组件绕过 _mapRenderUrl 直传带签名 URL，
/// 必须先去签名再传入，否则 token 轮换会导致磁盘缓存永不命中。
///
/// 降采样约定：
/// - memCacheWidth：按显示宽度 × 设备 DPR（LayoutBuilder 动态取），单轴缩放
///   保持纵横比，不按原图解码，控制内存位图体积；
/// - maxWidthDiskCache / maxHeightDiskCache：磁盘存缩放副本（CE 实现双轴
///   同给时按比例缩放不变形），不存原始大图。
class PostNetworkImage extends StatelessWidget {
  /// 帖子配图（卡片网格 / 详情 / 全屏预览器共用）。
  /// 磁盘副本长边上限 1080px（显示端最大即屏宽级别，预览器放大够用）。
  const PostNetworkImage({
    super.key,
    required this.url,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.errorWidget,
    this.viewerMode = false,
  }) : _diskMaxSide = 1080;

  final String url;
  final BoxFit fit;
  final double? width;
  final double? height;
  final int _diskMaxSide;

  /// 加载失败占位覆盖（null = 组件默认破损图图标）
  final Widget? errorWidget;

  /// v2.9.14 查看器模式（全屏预览器专用）：
  /// - 占位/错误底色纯黑（与查看器黑色背景一致，空帧不可见——治滑动闪烁）；
  /// - fadeIn 关闭（缓存命中直接显示，翻页无可见切换）；
  /// - 不做 memCacheWidth 降采样（磁盘副本已 ≤1080 限内存），
  ///   provider key 与 precacheImage 预取完全一致，邻页预取像素直接命中。
  final bool viewerMode;

  @override
  Widget build(BuildContext context) {
    return _CachedNetImage(
      url: url,
      fit: fit,
      width: width,
      height: height,
      diskMaxSide: _diskMaxSide,
      errorIcon: Icons.hide_image_outlined,
      errorWidget: errorWidget,
      viewerMode: viewerMode,
    );
  }
}

class AvatarNetworkImage extends StatelessWidget {
  /// 头像（UserAvatar 内嵌）。磁盘副本上限 128px：头像显示 24~68 逻辑 px，
  /// ×DPR 最高约 180 物理px，128 缩放副本够用且小图小存。
  const AvatarNetworkImage({
    super.key,
    required this.url,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.errorWidget,
  }) : _diskMaxSide = 128;

  final String url;
  final BoxFit fit;
  final double? width;
  final double? height;
  final int _diskMaxSide;

  /// 加载失败占位覆盖（null = 组件默认人形图标；UserAvatar 传首字圆占位不破版）
  final Widget? errorWidget;

  @override
  Widget build(BuildContext context) {
    return _CachedNetImage(
      url: url,
      fit: fit,
      width: width,
      height: height,
      diskMaxSide: _diskMaxSide,
      errorIcon: Icons.person_outline,
      errorWidget: errorWidget,
    );
  }
}

/// 共用配置基座（PostNetworkImage / AvatarNetworkImage 同一套参数口径）
class _CachedNetImage extends StatelessWidget {
  const _CachedNetImage({
    required this.url,
    required this.fit,
    required this.diskMaxSide,
    required this.errorIcon,
    this.width,
    this.height,
    this.errorWidget,
    this.viewerMode = false,
  });

  final String url;
  final BoxFit fit;
  final double? width;
  final double? height;
  final int diskMaxSide;
  final IconData errorIcon;
  final Widget? errorWidget;
  final bool viewerMode;

  @override
  Widget build(BuildContext context) {
    final double dpr =
        MediaQuery.maybeDevicePixelRatioOf(context) ?? 3.0;
    return LayoutBuilder(
      builder: (context, cons) {
        // 按显示宽度 × DPR 解码：单轴缩放保持纵横比，避免 exact 双轴变形
        // 查看器模式不做降采样（磁盘副本已 ≤1080），保 provider key 稳定供 precache 命中
        final double w = cons.maxWidth;
        final int? memCacheWidth = (!viewerMode && w.isFinite && w > 0)
            ? (w * dpr).round().clamp(16, 2048)
            : null;
        return CachedNetworkImage(
          imageUrl: url,
          cacheKey: url, // 渲染 URL 已无签名 query，稳定（见文件头约定）
          fit: fit,
          width: width,
          height: height,
          memCacheWidth: memCacheWidth,
          maxWidthDiskCache: diskMaxSide,
          maxHeightDiskCache: diskMaxSide,
          // 短淡入：命中缓存/网络回来自动渐显，避免闪图
          // 查看器模式关闭淡入 + 占位纯黑：翻页零可见切换（治滑动闪烁）
          fadeInDuration:
              viewerMode ? Duration.zero : const Duration(milliseconds: 150),
          fadeOutDuration: Duration.zero,
          placeholder: (_, _) => viewerMode
              ? const ColoredBox(color: Colors.black)
              : const _NetPlaceholder(Icons.hourglass_empty),
          // ImageErrorWidgetBuilder：(context, url, error) → 占位
          errorBuilder: (_, _, _) => viewerMode
              ? const ColoredBox(color: Colors.black)
              : (errorWidget ?? _NetPlaceholder(errorIcon)),
        );
      },
    );
  }
}

/// 占位/错误图：深海底色 + 半透明图标（与 SignedImage 占位口径一致）
class _NetPlaceholder extends StatelessWidget {
  const _NetPlaceholder(this.icon);

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.deep,
      alignment: Alignment.center,
      child: Icon(icon, color: AppColors.sub, size: 28),
    );
  }
}
