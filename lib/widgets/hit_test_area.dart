import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// 越界命中区：**布局零影响**的透明点击热区扩展。
///
/// 视觉 [child] 按原尺寸正常占位（行高/间距/字号完全不变）；命中范围 =
/// child 尺寸向四周扩展 [insets]（外层透明、可越出自身 bounds）。
///
/// 与「padding 撑大 GestureDetector」的本质区别：padding 会改变布局
/// （作者行被撑高、下方留白变大），本组件只改 hitTest 判定，布局树零变化。
///
/// 手势走 TapGestureRecognizer 正式参与竞技场：与滚动（drag）正常仲裁，
/// 滑动途中手指在热区抬起不会误触发；与外层卡片手势（跳详情）内层优先。
class HitTestArea extends SingleChildRenderObjectWidget {
  const HitTestArea({
    super.key,
    required this.insets,
    required this.onTap,
    super.child,
  });

  /// 命中区向四周扩展的透明边距（仅影响命中判定，不影响布局/绘制）
  final EdgeInsets insets;

  final VoidCallback onTap;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderHitTestArea(insets: insets, onTap: onTap);

  @override
  void updateRenderObject(
      BuildContext context, covariant RenderHitTestArea renderObject) {
    renderObject
      ..insets = insets
      ..onTap = onTap;
  }
}

class RenderHitTestArea extends RenderProxyBox {
  RenderHitTestArea({required EdgeInsets insets, required VoidCallback onTap})
      // ignore: prefer_initializing_formals —— 私有字段无法用初始化形参
      : _insets = insets,
        // ignore: prefer_initializing_formals
        _onTap = onTap;

  EdgeInsets _insets;
  set insets(EdgeInsets v) => _insets = v;

  VoidCallback _onTap;
  set onTap(VoidCallback v) {
    _onTap = v;
    _tap?.onTap = v;
  }

  TapGestureRecognizer? _tap;

  Rect get _expandedRect => Rect.fromLTWH(-_insets.left, -_insets.top,
      size.width + _insets.horizontal, size.height + _insets.vertical);

  @override
  void detach() {
    _tap?.dispose();
    _tap = null;
    super.detach();
  }

  // 越界命中：position 可落在自身 bounds 之外（父级 Row/Column 命中遍历
  // 会把相对坐标传给每个 child，由 child 自行决定是否接受 —— 本组件选择
  // 接受扩展矩形内的命中），从而在不改变布局的前提下扩大可点区域。
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (hitTestChildren(result, position: position) ||
        _expandedRect.contains(position)) {
      result.add(BoxHitTestEntry(this, position));
      return true;
    }
    return false;
  }

  @override
  void handleEvent(PointerEvent event, covariant HitTestEntry entry) {
    if (event is PointerDownEvent) {
      _tap ??= TapGestureRecognizer(debugOwner: this)
        ..onTap = _onTap;
      _tap!.addPointer(event);
    }
  }
}
