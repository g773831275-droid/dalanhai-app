import 'dart:io';

import 'package:cached_network_image_ce/cached_network_image.dart'
    hide DefaultCacheManager; // stub 版签名残缺，见下——统一取 io 实现
// CE 主入口的条件导出在分析期解析到 stub 分支（stub 构造缺
// cacheDirectoryProvider/metadataDirectoryProvider）——直连 io 实现拿全量构造签名。
// ignore: implementation_imports
import 'package:cached_network_image_ce/src/cache/default_cache_manager.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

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
      cacheManager: MediaImageCacheManager.instance,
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
      cacheManager: MediaImageCacheManager.instance,
    );
  }
}

/// 共用配置基座（PostNetworkImage / AvatarNetworkImage / ChatNetworkImage 同一套参数口径）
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
    this.cacheManager,
  });

  final String url;
  final BoxFit fit;
  final double? width;
  final double? height;
  final int diskMaxSide;
  final IconData errorIcon;
  final Widget? errorWidget;
  final bool viewerMode;

  /// null = 全局默认 manager；帖子/头像传独立 MediaImageCacheManager，
  /// 群聊传独立 ChatImageCacheManager —— 两条链路互不淘汰
  final BaseCacheManager? cacheManager;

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
          cacheManager: cacheManager,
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
          // 404（OSS chat/ 7 天真删后 TTL 到期重校验）也走这里 → 占位/灰块
          // viewerMode 错误占位同样可被 errorWidget 覆盖（群聊查看器传
          // 「图片已过期」文字；帖子查看器不传 → 恒黑底，行为不变）
          errorBuilder: (_, _, _) => errorWidget ??
              (viewerMode
                  ? const ColoredBox(color: Colors.black)
                  : _NetPlaceholder(errorIcon)),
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

/// 帖子/头像独立磁盘缓存管理器（2026-12-10：从「CE 默认 manager」改为显式实例）
///
/// 独立实例语义：CE 版 DefaultCacheManager 无 cacheKey 参数（Hive box 全局
/// 共享），与群聊链路（ChatImageCacheManager，4 天 TTL）各自独立——TTL
/// 配置互不外溢。
///
/// 配置语义（2026-12-10 显式调参，与 CE 源码默认值区分）：
/// - stalePeriod=30 天：帖子图片/头像为社区内容，本地图保留更久；
///   CE 默认值实际是 7 天（default_cache_manager.dart _kDefaultStalePeriod），
///   此前注释误写「30 天」已修正——非默认行为，是本类显式传入。
/// - maxNrOfCacheObjects=500：CE 默认 200 偏小（帖子多图 + 头像批量预热
///   一轮列表即超限，旧图被 TtlCleanupStrategy 淘汰 → 杀后台重进真重下），
///   调至 500 后缩略图副本体积上界约 50MB 量级，可接受。
/// - 群聊 ChatImageCacheManager（4 天 TTL / 500 对象）保持原配置不动。
class MediaImageCacheManager extends DefaultCacheManager {
  MediaImageCacheManager._()
      : super(
          stalePeriod: const Duration(days: 30),
          maxNrOfCacheObjects: 500,
        );

  static final MediaImageCacheManager instance = MediaImageCacheManager._();
}

/// 群聊图片独立磁盘缓存管理器（v2.9.16 图片本地缓存）
///
/// 独立缓存空间：CE 版 DefaultCacheManager 无 cacheKey 参数（Hive box 全局
/// 共享），通过独立 cacheDirectoryProvider/metadataDirectoryProvider 实现与
/// 帖子/头像链路（MediaImageCacheManager，30 天 TTL）的完全隔离——群聊
/// TTL 配置不外溢。
///
/// 配置语义（硬约束，如实陈述，不得夸大）：
/// - stalePeriod=4 天是「兜底淘汰」而非「精确过期」：OSS chat/ 对象 7 天真删
///   **不回写**消息 expired 标记。已知限制——对象已删、本地磁盘有副本且 TTL
///   未到时，CachedNetworkImage 命中磁盘不发请求，会在「删除日至本地 TTL
///   到期」窗口内短暂显示旧图，最坏 ≤4 天，仅影响已看过图的老消息。
///   禁止宣称「删图即立刻变灰」「缓存保证过期」。
/// - TTL 到期后 validTill 过期 → 按 cache miss 处理 → 重新发起网络请求校验
///   （CE 源码 default_cache_manager.dart L348：`validTill.isBefore(now)` →
///   `_downloadFile` 重下）；对象已删（404）→ 抛错 → errorBuilder → 灰块，
///   链路真实走网络，不白屏不静默保留。
/// - maxNrOfCacheObjects=500：文件数上限触发清理。缩略图磁盘副本 ≤50KB/张，
///   体积上界约 25MB（CE 版无体积上限参数，靠磁盘缩放副本间接控制）。
/// - 本期不加 HEAD/if-none-match 严格校验，不追求「删图即灰」；如需严格版
///   另立任务。
class ChatImageCacheManager extends DefaultCacheManager {
  ChatImageCacheManager._()
      : super(
          stalePeriod: const Duration(days: 4),
          maxNrOfCacheObjects: 500,
          cacheDirectoryProvider: () async {
            final Directory tmp = await getTemporaryDirectory();
            return Directory('${tmp.path}/chat_image_cache');
          },
          metadataDirectoryProvider: () async {
            final Directory tmp = await getTemporaryDirectory();
            return Directory('${tmp.path}/chat_image_cache_meta');
          },
        );

  static final ChatImageCacheManager instance = ChatImageCacheManager._();
}

/// 群聊图片磁盘缓存组件（气泡缩略图 / 引用小图 / 全屏大图统一入口）
///
/// URL 约定同 PostNetworkImage：渲染 URL 已由 MediaSignCache._mapRenderUrl
/// 剥离签名 query，形态恒 `https://img.idalanhai.com/<path>`，磁盘缓存 key
/// 稳定。thumbKey 与 key 为不同 URL，缩略图与大图各自缓存、互不干扰。
///
/// 磁盘副本上限：
/// - thumb 模式 300px（对应缩略图规格 300px/q60）；
/// - viewer 模式 1080px（原图长边 ≤1080，全屏查看够用），仅点开时加载，
///   不随列表预加载（现状 push 才挂载，天然满足）。
class ChatNetworkImage extends StatelessWidget {
  const ChatNetworkImage({
    super.key,
    required this.url,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.viewerMode = false,
    this.errorWidget,
  }) : _diskMaxSide = viewerMode ? 1080 : 300;

  final String url;
  final BoxFit fit;
  final double? width;
  final double? height;

  /// 全屏查看器模式：黑底占位、零淡入、命中秒显（与 PostNetworkImage 同语义）
  final bool viewerMode;

  /// 加载失败占位覆盖（气泡缩略图传「图片已过期」灰块；引用小图传「图」占位）
  final Widget? errorWidget;

  final int _diskMaxSide;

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
      cacheManager: ChatImageCacheManager.instance,
    );
  }
}
