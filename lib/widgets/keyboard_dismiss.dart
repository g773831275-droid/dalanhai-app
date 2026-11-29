import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// v2.9.13 键盘收起 bug：Flutter 移动端默认点击输入框外部不自动放弃焦点。
/// 评论区 / 群聊 / 私信 / 发帖等输入框统一配置：
///   onTapOutside: unfocusOnTapOutside
/// 点空白（非输入框区域）即收起键盘；按钮/气泡等交互元素手势照常触发不受影响。
/// unfocus 之外追加 TextInput.hide 系统级收起 IME：发帖页等带自定义 focusNode
/// 的场景存在焦点已清但 IME 残留的设备表现，双保险保证键盘一定收起。
void unfocusOnTapOutside(PointerDownEvent _) {
  FocusManager.instance.primaryFocus?.unfocus();
  SystemChannels.textInput.invokeMethod('TextInput.hide');
}
