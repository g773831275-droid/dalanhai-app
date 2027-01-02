import 'dart:math';

import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../services/image_save_service.dart';
import '../services/media_sign_cache.dart';
import '../theme/colors.dart';
import 'alert_toast.dart';
import 'net_image.dart';

/// v2.9.4 港口多图流式布局 + 全屏大图预览器（自研，零第三方依赖）
///
/// 布局规则（卡片与详情页共用 [PostImageGrid]）：
///   1 图 = 全宽 16:9；2/3 图 = 一行等分；4 图 = 2×2 田字格；>4 张卡片只展示前 4
/// 预览器能力：
///   PageView 左右切换同组全部图片（含卡片未展示的）；
///   InteractiveViewer 捏合缩放 + 双击放大/还原；
///   单指下滑跟手关闭（未放大时），缩放状态下正常平移图片；
///   长按弹出「保存图片 / 取消」（保存前叠加昵称水印，见 ImageSaveService）；
///   加载复用 MediaSignCache 时效签名链路，失败统一占位图。

// ══════════════════════════════════════════════════════════
// 多图网格（卡片 / 详情页共用）
// ══════════════════════════════════════════════════════════

/// 帖子多图网格：1 图全宽 / 2 图并排 / 3 图一行三张 / 4 图田字格
/// [keys] 为全部附件 key（决定数量）；网格内最多渲染 4 张，预览器可看全部
/// [authorUid]/[authorNickname] 发帖人信息（长按保存水印溯源用，昵称可空）：
/// 必须由调用方从帖子数据传入（后端实时下发），查看器内不反推作者
class PostImageGrid extends StatelessWidget {
  const PostImageGrid({
    super.key,
    required this.postId,
    required this.keys,
    required this.authorUid,
    required this.authorNickname,
    this.spacing = 4,
    this.padding = EdgeInsets.zero,
  });

  final int postId;
  final List<String> keys;
  final int authorUid;
  final String? authorNickname;
  final double spacing;
  final EdgeInsetsGeometry padding;

  void _open(BuildContext context, int index) {
    showImageViewer(
      context,
      postId: postId,
      count: keys.length,
      initialIndex: index,
      authorUid: authorUid,
      authorNickname: authorNickname,
    );
  }

  Widget _cell(BuildContext context, int index, {double radius = 10}) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SignedImageThumb(postId: postId, index: index, onTap: () => _open(context, index)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final int n = keys.length.clamp(0, 4);
    if (n == 0) return const SizedBox.shrink();

    Widget body;
    switch (n) {
      case 1:
        body = AspectRatio(aspectRatio: 16 / 9, child: _cell(context, 0, radius: 12));
        break;
      case 2:
        body = AspectRatio(
          aspectRatio: 2 / 0.85, // 两列等高，总高约屏宽 42%
          child: Row(children: [
            Expanded(child: _cell(context, 0)),
            SizedBox(width: spacing),
            Expanded(child: _cell(context, 1)),
          ]),
        );
        break;
      case 3:
        body = AspectRatio(
          aspectRatio: 3 / 0.85,
          child: Row(children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) SizedBox(width: spacing),
              Expanded(child: _cell(context, i)),
            ],
          ]),
        );
        break;
      default: // 4 → 2×2
        body = Column(children: [
          Row(children: [
            Expanded(child: AspectRatio(aspectRatio: 4 / 3, child: _cell(context, 0))),
            SizedBox(width: spacing),
            Expanded(child: AspectRatio(aspectRatio: 4 / 3, child: _cell(context, 1))),
          ]),
          SizedBox(height: spacing),
          Row(children: [
            Expanded(child: AspectRatio(aspectRatio: 4 / 3, child: _cell(context, 2))),
            SizedBox(width: spacing),
            Expanded(child: AspectRatio(aspectRatio: 4 / 3, child: _cell(context, 3))),
          ]),
        ]);
    }
    return Padding(padding: padding, child: body);
  }
}

/// 缩略图（点击进预览器）：FutureBuilder 签名 URL + 失败占位 + 渐入
class SignedImageThumb extends StatefulWidget {
  const SignedImageThumb({
    super.key,
    required this.postId,
    required this.index,
    required this.onTap,
  });

  final int postId;
  final int index;
  final VoidCallback onTap;

  @override
  State<SignedImageThumb> createState() => _SignedImageThumbState();
}

/// v2.9.13 修复：FutureBuilder 的 future 必须稳定——此前在 build 里每次新建
/// Future 实例，父级任意 setState（如评论区逐字输入刷新发送按钮）都会让
/// FutureBuilder 回退 waiting 态，图片闪成占位符再重现（每键一次闪一次）。
/// 改 StatefulWidget 在 initState/didUpdateWidget 持有同一 Future，
/// postId/index 未变时 rebuild 复用既有 Future，不再闪烁。
class _SignedImageThumbState extends State<SignedImageThumb> {
  late Future<String?> _future;

  @override
  void initState() {
    super.initState();
    _future = MediaSignCache.instance.urlFor(widget.postId, index: widget.index);
  }

  @override
  void didUpdateWidget(covariant SignedImageThumb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.postId != widget.postId || oldWidget.index != widget.index) {
      _future = MediaSignCache.instance.urlFor(widget.postId, index: widget.index);
    }
  }

  @override
  Widget build(BuildContext context) {
    final VoidCallback onTap = widget.onTap;
    return GestureDetector(
      onTap: onTap,
      child: FutureBuilder<String?>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const _ViewerPlaceholder(icon: Icons.hourglass_empty);
          }
          final String? url = snap.data;
          if (url == null) {
            return const _ViewerPlaceholder(icon: Icons.hide_image_outlined);
          }
          // v2.9.14：Image.network → 磁盘缓存 + 降采样组件（组件内置 150ms 淡入）
          return PostNetworkImage(
            url: url,
            fit: BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
          );
        },
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════
// 全屏大图预览器
// ══════════════════════════════════════════════════════════

/// 唤起全屏大图预览（透明路由，黑色渐入）
/// [authorUid]/[authorNickname] 发帖人信息（保存水印溯源用，由调用方传入）
/// [urlByIndex] 自定义 URL 解析器（2027-01-02 群聊图片方案 B 统一接入）：
/// 传它则不走 postId 基 media/sign 签名链（群聊是 ossKey 基 urlForKey），
/// 此时 [postId] 传 null 不使用；单图传 count=1
Future<void> showImageViewer(
  BuildContext context, {
  int? postId,
  required int count,
  int initialIndex = 0,
  required int authorUid,
  required String? authorNickname,
  Future<String?> Function(int index)? urlByIndex,
}) {
  // 两条签名链必须二选一（修 01-02 bug：原 assert 条件写反，
  // 把「两条链同时给」的群聊调用直接 assert 拒掉导致图片点不开）
  assert(
      (urlByIndex != null) != (postId != null),
      'postId（帖子签名链）与 urlByIndex（自定义解析链）必须二选一');
  return Navigator.of(context, rootNavigator: true).push(PageRouteBuilder(
    opaque: false,
    transitionDuration: const Duration(milliseconds: 200),
    reverseTransitionDuration: const Duration(milliseconds: 150),
    pageBuilder: (_, _, _) => _ImageViewerPage(
      postId: postId,
      count: count,
      initialIndex: initialIndex,
      authorUid: authorUid,
      authorNickname: authorNickname,
      urlByIndex: urlByIndex,
    ),
    transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
  ));
}

class _ImageViewerPage extends StatefulWidget {
  const _ImageViewerPage({
    required this.count,
    this.postId,
    required this.initialIndex,
    required this.authorUid,
    required this.authorNickname,
    this.urlByIndex,
  });

  /// 帖子 id（urlByIndex == null 时走 MediaSignCache.urlFor 签名链）
  final int? postId;
  final int count;
  final int initialIndex;

  /// 发帖人信息（保存图片水印溯源用；昵称可空，空回退「船长+uid」）
  final int authorUid;
  final String? authorNickname;

  /// 自定义 URL 解析链（群聊 ossKey 基签名，见 showImageViewer 注释）
  final Future<String?> Function(int index)? urlByIndex;

  @override
  State<_ImageViewerPage> createState() => _ImageViewerPageState();
}

class _ImageViewerPageState extends State<_ImageViewerPage> {
  late final PageController _pageCtrl = PageController(initialPage: widget.initialIndex);
  final TransformationController _transform = TransformationController();
  bool _zoomed = false; // 图片处于放大态（>1.05x）→ 下滑关闭禁用，交给缩放平移
  TapDownDetails? _doubleTapDetails;

  // ── v2.9.14 滑动闪烁修复：状态与图片区解耦（ValueNotifier 局部刷新）──
  // URL 一次性预取（治③：future 稳定化，补 f5d101a 查看器漏修——每页
  // FutureBuilder 内联 new future 导致重建即回 waiting 深色占位）；
  // 翻页/拖拽不再整页 setState（治⑤），图片区不随翻页 rebuild。
  late final ValueNotifier<List<String?>> _urlsN =
      ValueNotifier<List<String?>>(List<String?>.filled(widget.count, null));
  late final ValueNotifier<int> _indexN = ValueNotifier<int>(widget.initialIndex);
  final ValueNotifier<double> _dragN = ValueNotifier<double>(0);
  bool _closing = false; // 下滑关闭已触发（双指多路 up/cancel 防重入）
  int _pageIndex = 0; // 手势逻辑用（非 UI），同步自 onPageChanged
  // 保存中遮罩开关（下载+水印合成+入库期间挡重复触发）
  final ValueNotifier<bool> _savingN = ValueNotifier<bool>(false);

  @override
  void initState() {
    super.initState();
    _loadUrls();
  }

  /// 一次性取全部时效签名 URL（MediaSignCache 内存命中时微任务级完成），
  /// URL 到位后预取当前 ±1 页（治①：邻页像素提前进 ImageCache）
  Future<void> _loadUrls() async {
    for (var i = 0; i < widget.count; i++) {
      // 双链路分流：urlByIndex（群聊 ossKey 基）优先；缺省走 postId 基签名
      final String? url = widget.urlByIndex != null
          ? await widget.urlByIndex!(i)
          : await MediaSignCache.instance
              .urlFor(widget.postId!, index: i);
      if (!mounted) return;
      final List<String?> next = List<String?>.from(_urlsN.value);
      next[i] = url;
      _urlsN.value = next;
      _precacheAround(_pageIndex);
    }
  }

  /// 预取当前页 ±1 页：与 PostNetworkImage(viewerMode) 的 provider key
  /// 完全一致（viewerMode 不降采样），预取像素直接命中 ImageCache
  void _precacheAround(int index) {
    final BuildContext ctx = context;
    if (!ctx.mounted) return;
    for (final int k in <int>[index - 1, index + 1]) {
      if (k < 0 || k >= widget.count) continue;
      final String? u = _urlsN.value[k];
      if (u != null) {
        precacheImage(CachedNetworkImageProvider(u), ctx);
      }
    }
  }

  @override
  void dispose() {
    _urlsN.dispose();
    _indexN.dispose();
    _dragN.dispose();
    _savingN.dispose();
    _pageCtrl.dispose();
    _transform.dispose();
    super.dispose();
  }

  double get _scale => _transform.value.getMaxScaleOnAxis();

  void _onDoubleTap() {
    if (_scale > 1.05) {
      _transform.value = Matrix4.identity();
      _zoomed = false;
    } else {
      const double target = 2.5;
      final Offset? pos = _doubleTapDetails?.localPosition;
      if (pos == null) {
        _transform.value = Matrix4.identity()
          ..scaleByDouble(target, target, 1.0, 1);
      } else {
        // 以双击点为锚点放大：T(anchor) · S · T(-anchor)
        _transform.value = Matrix4.identity()
          ..translateByDouble(pos.dx, pos.dy, 0, 1)
          ..scaleByDouble(target, target, 1.0, 1)
          ..translateByDouble(-pos.dx, -pos.dy, 0, 1);
      }
      _zoomed = true;
    }
  }

  void _onPointerMove(PointerMoveEvent e) {
    if (_closing || _zoomed || _scale > 1.05) return;
    // 只跟手向下、且纵向占主导的位移（横向让给 PageView 切页）
    if (e.delta.dy > 0 && e.delta.dy > e.delta.dx.abs()) {
      _dragN.value += e.delta.dy; // ValueNotifier 局部刷新，不整页 setState
    }
  }

  void _onPointerUp() {
    // 双指手势：每根手指各触发一次 up/cancel，第一根 pop 关闭查看器后，
    // 第二根的 up 若再 pop 会把底下页面也弹掉（黑屏）——防重入只关一次
    if (_closing) return;
    final double d = _dragN.value;
    _dragN.value = 0; // 无论关不关都清零，防残留累积（否则短滑后小滑会误触发）
    if (d > 130) {
      _closing = true;
      Navigator.of(context).pop();
    }
  }

  // ── 长按保存图片 ──────────────────────────────────────────
  // 与双击缩放（双击识别器）、下滑关闭（Listener 裸指针）、横滑切页
  // （PageView 拖拽）手势互不冲突：长按是独立识别器，按住不动才触发。

  void _showSaveSheet() {
    final String? url = _urlsN.value[_pageIndex];
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF0B1220),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (BuildContext sheetCtx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.save_alt_outlined, color: Color(0xFFEAF2FF)),
                title: const Text(
                  '保存图片',
                  style: TextStyle(color: Color(0xFFEAF2FF), fontSize: 16),
                ),
                subtitle: const Text(
                  '保存的图片带水印',
                  style: TextStyle(color: AppColors.textHint, fontSize: 12),
                ),
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  _saveImage(url);
                },
              ),
              ListTile(
                leading: const Icon(Icons.close, color: AppColors.textSecondary),
                title: const Text(
                  '取消',
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 16),
                ),
                onTap: () => Navigator.of(sheetCtx).pop(),
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  Future<void> _saveImage(String? url) async {
    if (_savingN.value) return; // 防重复触发
    if (url == null) {
      // URL 未到位（图未加载完/签名失败）——不给保存入口走失败路径
      showAlertToast(context, '图片未加载完成，无法保存');
      return;
    }
    _savingN.value = true;
    final String? error = await ImageSaveService.saveWithWatermark(
      url,
      posterUid: widget.authorUid,
      posterNickname: widget.authorNickname,
    );
    _savingN.value = false;
    if (!mounted) return;
    if (error == null) {
      showSuccessToast(context, '已保存到相册');
    } else {
      showAlertToast(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Listener(
        onPointerDown: (_) {
          // 新手势起点清零：上次短滑未过阈值的残留会污染下次判定
          if (!_closing) _dragN.value = 0;
        },
        onPointerMove: _onPointerMove,
        onPointerUp: (_) => _onPointerUp(),
        onPointerCancel: (_) => _onPointerUp(),
        // 下滑跟手位移：仅拖拽容器局部重建（ValueListenableBuilder）
        child: ValueListenableBuilder<double>(
          valueListenable: _dragN,
          builder: (context, drag, _) {
            final double fade = (1 - min(drag, 300) / 300).clamp(0.3, 1.0);
            return AnimatedContainer(
              duration: drag == 0 ? const Duration(milliseconds: 180) : Duration.zero,
              curve: Curves.easeOut,
              transform: Matrix4.translationValues(0, drag, 0),
              color: Colors.black.withValues(alpha: fade.clamp(0.0, 1.0)),
              child: Stack(children: [
                // v2.9.14：allowImplicitScrolling 保活 ±1 页（治②离屏销毁重建，
                // 滑回不再闪）；onPageChanged 零 setState，图片区不随翻页 rebuild
                PageView.builder(
                  controller: _pageCtrl,
                  itemCount: widget.count,
                  allowImplicitScrolling: true,
                  onPageChanged: (i) {
                    _pageIndex = i;
                    _indexN.value = i;
                    _transform.value = Matrix4.identity();
                    _zoomed = false;
                    _dragN.value = 0;
                    _precacheAround(i);
                  },
                  itemBuilder: (_, i) => Center(
                    child: InteractiveViewer(
                      transformationController: _transform,
                      minScale: 1.0,
                      maxScale: 4.0,
                      onInteractionStart: (_) => _zoomed = _scale > 1.05,
                      child: GestureDetector(
                        onDoubleTapDown: (d) => _doubleTapDetails = d,
                        onDoubleTap: _onDoubleTap,
                        onLongPress: _showSaveSheet,
                        // URL 预取完成后直接取索引用（无 FutureBuilder，
                        // 重建不再回 waiting 占位——治③）；URL 未到位显示
                        // 纯黑占位（与查看器背景一致，空帧不可见）
                        child: ValueListenableBuilder<List<String?>>(
                          valueListenable: _urlsN,
                          builder: (context, urls, _) {
                            final String? url = urls[i];
                            if (url == null) {
                              return const ColoredBox(color: Colors.black);
                            }
                            return PostNetworkImage(
                              url: url,
                              fit: BoxFit.contain,
                              width: double.infinity,
                              height: double.infinity,
                              viewerMode: true, // 占位纯黑 + 无 fadeIn
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
                // 保存中遮罩：下载+合成+入库期间居中小胶囊，挡重复触发
                ValueListenableBuilder<bool>(
                  valueListenable: _savingN,
                  builder: (context, saving, _) {
                    if (!saving) return const SizedBox.shrink();
                    return Positioned.fill(
                      child: ColoredBox(
                        color: Colors.black.withValues(alpha: 0.35),
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 20, vertical: 14),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0B1220),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                  color: Colors.white24, width: 1),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: const [
                                SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2.2,
                                      color: Color(0xFFEAF2FF)),
                                ),
                                SizedBox(width: 12),
                                Text(
                                  '正在保存…',
                                  style: TextStyle(
                                      color: Color(0xFFEAF2FF),
                                      fontSize: 14),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
                // 顶部：页码（ValueNotifier 局部刷新，不触发图片区）+ 关闭
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    child: Row(children: [
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.white70),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                      Expanded(
                        child: ValueListenableBuilder<int>(
                          valueListenable: _indexN,
                          builder: (context, idx, _) => Text(
                            '${idx + 1} / ${widget.count}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                color: AppColors.textTertiary, fontSize: 13),
                          ),
                        ),
                      ),
                      const SizedBox(width: 48),
                    ]),
                  ),
                ),
              ]),
            );
          },
        ),
      ),
    );
  }
}

/// 缩略图占位图（深海底色 + 图标，与 App 主题一致）
/// 供 SignedImageThumb 使用；查看器大图区占位已改纯黑（治滑动闪烁）
class _ViewerPlaceholder extends StatelessWidget {
  const _ViewerPlaceholder({required this.icon});
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.deep,
      alignment: Alignment.center,
      child: Icon(icon, color: AppColors.sub, size: 36),
    );
  }
}
