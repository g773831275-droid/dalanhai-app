import 'dart:async';

import 'package:flutter/material.dart';

/// UGC 图片/文件上传类审核报错的统一「醒目 Toast」（v2.9.5 表单报错规范）。
///
/// 规范（区别于旧版页面底部淡色半透明浮条 SnackBar）：
/// - 高对比不透明底色 + 描边 + 红色 #ef4444 文字 + 图标，屏幕中央弹出
/// - 默认展示 2500ms 后自动消失，点击可提前关闭
/// - 适用于：头像审核失败、帖子配图审核失败等「上传类」报错；
///   单行文本输入类（昵称/简介）报错请用控件下方内联红字，不要用本组件
void showAlertToast(
  BuildContext context,
  String msg, {
  Duration duration = const Duration(milliseconds: 2500),
}) {
  _showAccentToast(context, msg, const Color(0xFFEF4444), duration);
}

/// 成功类反馈 Toast（查看器保存图片等「成功完成」提示）：
/// 与 [showAlertToast] 同版式，绿色高亮，1600ms 自动消失
void showSuccessToast(
  BuildContext context,
  String msg, {
  Duration duration = const Duration(milliseconds: 1600),
}) {
  _showAccentToast(context, msg, const Color(0xFF34D399), duration);
}

void _showAccentToast(
  BuildContext context,
  String msg,
  Color accent,
  Duration duration,
) {
  final OverlayState? overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _AccentToastView(
      message: msg,
      accent: accent,
      duration: duration,
      onDismiss: () {
        if (entry.mounted) entry.remove();
      },
    ),
  );
  overlay.insert(entry);
}

class _AccentToastView extends StatefulWidget {
  const _AccentToastView({
    required this.message,
    required this.accent,
    required this.duration,
    required this.onDismiss,
  });

  final String message;
  final Color accent;
  final Duration duration;
  final VoidCallback onDismiss;

  @override
  State<_AccentToastView> createState() => _AccentToastViewState();
}

class _AccentToastViewState extends State<_AccentToastView> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.duration, widget.onDismiss);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 避开状态栏与底部导航，屏幕中央偏上
    return Positioned(
      top: MediaQuery.of(context).size.height * 0.38,
      left: 32,
      right: 32,
      child: Material(
        color: Colors.transparent,
        child: GestureDetector(
          onTap: widget.onDismiss, // 点击提前关闭
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            decoration: BoxDecoration(
              color: const Color(0xFF0B1220), // 高对比：不透明深底
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: widget.accent, width: 1.2),
              boxShadow: const [
                BoxShadow(color: Color(0x99000000), blurRadius: 24, offset: Offset(0, 8)),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  widget.accent == const Color(0xFFEF4444)
                      ? Icons.error_outline
                      : Icons.check_circle_outline,
                  color: widget.accent,
                  size: 22,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    widget.message,
                    style: TextStyle(
                      color: widget.accent,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
