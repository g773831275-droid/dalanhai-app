import 'package:collection/collection.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../pages/user_profile_page.dart';
import '../services/chat_link_util.dart';
import '../services/cloud_api.dart';
import '../theme/colors.dart';

/// 帖子正文 @昵称 + 外链 富文本渲染（v2.9.9，对齐评论区 _buildContentSpans 行为）：
/// - @ 正则与评论区一致：@[^@\s，。！？；、]+（含 @ 前缀整段命中）
/// - @ 段落 AppColors.sky 高亮可点击 → /api/users/search 精确匹配 → 跳对方主页；
///   未登录/找不到/接口异常 → toast 提示（与评论同口径）
/// - v2.9.20 正文外链识别（复用群聊 chat_link_util 白名单口径）：
///   轻点链接 → 白名单直开系统浏览器 / 非白名单先弹风险提示；
///   链接样式蓝色下划线（与群聊一致），并纳入文本流参与选区。
/// 评论区自身渲染保持原实现不动，本组件仅供帖子正文使用。
/// recognizer 按 @名 / 链接 缓存复用（跨 rebuild 保持同实例防手势中断），State 销毁统一释放。
///
/// v2.9.20 selectable 模式（X 推文同款划词复制）：
/// - selectable=true → SelectableText.rich：长按/拖动自由划选任意片段，
///   选区跨普通文字与链接连续（SelectableText 整段统一 selectable）；
///   轻点链接仍触发跳转（tap 与长按选择手势分离，与 X 交互一致）
/// - selectable=false（默认）→ 原 Text.rich，卡片预览等场景行为不变
class MentionText extends StatefulWidget {
  const MentionText({
    super.key,
    required this.text,
    this.style,
    this.selectable = false,
  });

  final String text;

  /// 非 @/链接 文本的基础样式（详情页正文/卡片正文字体各不相同）
  final TextStyle? style;

  /// 详情页正文 true：可选区划词复制；卡片预览等保持 false
  final bool selectable;

  @override
  State<MentionText> createState() => _MentionTextState();
}

class _MentionTextState extends State<MentionText> {
  static final RegExp _mentionRegex = RegExp(r'@[^@\s，。！？；、]+');

  final Map<String, TapGestureRecognizer> _mentionTaps = <String, TapGestureRecognizer>{};
  final Map<String, TapGestureRecognizer> _linkTaps = <String, TapGestureRecognizer>{};

  TapGestureRecognizer _recognizerOf(String name) {
    return _mentionTaps.putIfAbsent(name, () {
      final r = TapGestureRecognizer();
      r.onTap = () => _openMentionProfile(name);
      return r;
    });
  }

  TapGestureRecognizer _linkRecognizerOf(String url) {
    return _linkTaps.putIfAbsent(url, () {
      final r = TapGestureRecognizer();
      r.onTap = () => openExternalLink(context, url);
      return r;
    });
  }

  @override
  void dispose() {
    for (final r in _mentionTaps.values) {
      r.dispose();
    }
    for (final r in _linkTaps.values) {
      r.dispose();
    }
    _mentionTaps.clear();
    _linkTaps.clear();
    super.dispose();
  }

  /// 点击 @昵称 → 昵称精确匹配 → 跳对方主页（游客可读，无需登录）；
  /// 找不到/接口异常 → toast；
  /// v2.9.11 账号注销：命中已注销用户 → 静默不跳转不弹窗（AGENTS.md §12.1.4）
  Future<void> _openMentionProfile(String name) async {
    try {
      final list = await CloudApi.instance.searchUsers(name, includeClosed: true);
      final match = list.where((u) => u.nickname == name).firstOrNull;
      if (!mounted) return;
      if (match == null) {
        _toast('未找到该船员');
        return;
      }
      if (match.closed) return; // 已注销用户：无响应（不跳转/不报错/不弹窗）
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => UserProfilePage(uid: match.userId)),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      _toast(e.code == 401 ? '登录已失效，请重新登录' : '未找到该船员');
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
          content: Text(msg, style: const TextStyle(color: AppColors.textPrimary, fontSize: 13)),
          backgroundColor: AppColors.cardSolid,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(milliseconds: 800)),
    );
  }

  /// 构建 spans：URL 段优先切出（URL 正则含 @ 不会与 @段冲突——URL 本体吞 @），
  /// URL 之间的普通文本内再切 @提及段
  List<InlineSpan> _buildSpans(TextStyle base) {
    final text = widget.text;
    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final RegExpMatch m in kUrlPattern.allMatches(text)) {
      final link = trimTrailingPunctuation(m.group(0)!);
      final linkEnd = m.start + link.length;
      if (m.start > cursor) {
        _buildMentionSpans(spans, text.substring(cursor, m.start), base);
      }
      spans.add(TextSpan(
        text: link,
        style: base.copyWith(
          color: const Color(0xFF1668DC), // 与群聊 LinkifiedText 同款链接蓝
          decoration: TextDecoration.underline,
        ),
        recognizer: _linkRecognizerOf(link),
      ));
      cursor = linkEnd;
    }
    if (cursor < text.length) {
      _buildMentionSpans(spans, text.substring(cursor), base);
    }
    return spans;
  }

  void _buildMentionSpans(List<InlineSpan> spans, String seg, TextStyle base) {
    var last = 0;
    for (final m in _mentionRegex.allMatches(seg)) {
      if (m.start > last) {
        spans.add(TextSpan(text: seg.substring(last, m.start), style: base));
      }
      final name = m.group(0)!.substring(1);
      spans.add(TextSpan(
        text: m.group(0), // 含 @ 前缀
        style: base.copyWith(color: AppColors.sky),
        recognizer: _recognizerOf(name),
      ));
      last = m.end;
    }
    if (last < seg.length) {
      spans.add(TextSpan(text: seg.substring(last), style: base));
    }
  }

  @override
  Widget build(BuildContext context) {
    final base = widget.style ??
        const TextStyle(fontSize: 14, height: 1.5, color: Color(0xFFEAF2FF));
    final spans = _buildSpans(base);
    if (widget.selectable) {
      return SelectableText.rich(
        TextSpan(children: spans),
        style: base,
      );
    }
    return Text.rich(TextSpan(children: spans));
  }
}
