import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../pages/cloud_post_detail_page.dart';
import '../services/cloud_api.dart';
import '../services/cloud_models.dart';
import '../widgets/alert_toast.dart';

/// v2.9.16 阶段5 群聊外链识别：文本正则提取 http/https → 蓝色可点，
/// 白名单主域（含子域）直接系统浏览器打开；非白名单先弹风险提示。
/// 本期不做 link unfurling（不抓标题/封面，规避 SSRF 与反爬）。
///
/// v3.x 帖子分享链接拦截：`idalanhai.top/post/<id>` 不再出 App——
/// 直接拉详情在站内打开（私信/群聊收到的帖子分享消息点击进详情的统一入口）。

/// 白名单（主域匹配含子域；汽水音乐 share 域 qishui.douyin.com 已被 douyin.com
/// 主域覆盖，显式列出便于后续单独调整）
const List<String> kLinkWhitelist = <String>[
  // 短视频/内容
  'douyin.com',
  'qishui.douyin.com',
  'bilibili.com',
  'xiaohongshu.com',
  'ixigua.com',
  'kuaishou.com',
  'weibo.com',
  // 电商
  'taobao.com',
  'tmall.com',
  'jd.com',
  'pinduoduo.com',
  'xianyu.com',
  'suning.com',
  'vip.com',
  '1688.com',
  'yangkeduo.com',
  // 音乐
  'y.qq.com',
  'music.163.com',
  'kugou.com',
  'kuwo.cn',
  'kg.qq.com',
  'changba.com',
];

/// http/https 链接正则：到空白/引号/尖括号为止，剔除中文/英文尾部标点
final RegExp kUrlPattern =
    RegExp(r'https?://[^\s<>"，。！？；：、）】」》]+');

/// 剥掉尾部的英文标点/括号（URL 本体不含这些结尾）
String trimTrailingPunctuation(String u) {
  while (u.isNotEmpty && ')]}>,.;!?\u2019\u201d'.contains(u[u.length - 1])) {
    // 右括号仅在前面存在配对左括号时保留——简单策略：一律剥除尾括号
    u = u.substring(0, u.length - 1);
  }
  return u;
}

/// host 是否命中白名单（主域匹配含子域：a.douyin.com 命中 douyin.com）
bool isWhitelistedHost(String host) {
  final String h = host.toLowerCase();
  for (final String d in kLinkWhitelist) {
    if (h == d || h.endsWith('.$d')) return true;
  }
  return false;
}

/// 帖子分享链接正则（官网 post 路由，落地页/深度链接/消息卡片共用约定）
final RegExp kPostLinkPattern = RegExp(r'https?://(?:www\.)?idalanhai\.top/post/(\d+)');

/// 帖子链接 → App 内打开详情（拉取失败静默回落外链流程）。
/// 返回 true = 已识别为帖子链接并处理；false = 非帖子链接。
Future<bool> _openPostDetail(BuildContext context, String url) async {
  final m = kPostLinkPattern.firstMatch(trimTrailingPunctuation(url));
  if (m == null) return false;
  final int? postId = int.tryParse(m.group(1)!);
  if (postId == null || postId <= 0) return false;
  try {
    final CloudPost post =
        await CloudApi.instance.fetchPostDetail(postId).timeout(const Duration(seconds: 12));
    if (!context.mounted) return true;
    Navigator.of(context, rootNavigator: true)
        .push(MaterialPageRoute(builder: (_) => CloudPostDetailPage(post: post)));
    return true;
  } catch (_) {
    if (context.mounted) showAlertToast(context, '帖子加载失败，请稍后重试');
    return true; // 识别为帖子链接但不放行外链（避免落到外部浏览器）
  }
}

/// 打开外链：帖子链接 → 站内详情；白名单直开；非白名单先弹风险提示，确认后跳转
Future<void> openExternalLink(BuildContext context, String url) async {
  final Uri? uri = Uri.tryParse(url);
  if (uri == null || uri.host.isEmpty) return;
  if (await _openPostDetail(context, url)) return;
  if (!context.mounted) return;
  if (isWhitelistedHost(uri.host)) {
    await _launch(url);
    return;
  }
  final bool? go = await showDialog<bool>(
    context: context,
    builder: (BuildContext ctx) => AlertDialog(
      backgroundColor: const Color(0xFF101B2B),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      title: const Text('即将离开大蓝海',
          style: TextStyle(color: Color(0xFFFF8A70), fontSize: 16)),
      content: Text(
        '即将前往外部网站：\n${uri.host}\n\n请注意辨别链接真伪，谨防诈骗。',
        style: const TextStyle(
            color: Color(0xFFEAF2FF), fontSize: 13, height: 1.5),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('取消',
              style: TextStyle(color: Color(0xFFC6D2E2))),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('继续访问',
              style: TextStyle(color: Color(0xFFFF8A70))),
        ),
      ],
    ),
  );
  if (go == true) await _launch(url);
}

Future<void> _launch(String url) async {
  try {
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } catch (_) {
    // 打不开（无浏览器/无效链接）静默，不打断聊天
  }
}

/// 文本 → 链接可点富文本（蓝色下划线样式，其余原样式）
class LinkifiedText extends StatefulWidget {
  final String text;
  final TextStyle baseStyle;
  final Future<void> Function(BuildContext, String)? onLinkTap; // 弹窗/跳转处理
  const LinkifiedText({
    super.key,
    required this.text,
    required this.baseStyle,
    this.onLinkTap,
  });

  @override
  State<LinkifiedText> createState() => _LinkifiedTextState();
}

class _LinkifiedTextState extends State<LinkifiedText> {
  final List<TapGestureRecognizer> _recognizers = <TapGestureRecognizer>[];

  @override
  void dispose() {
    for (final TapGestureRecognizer r in _recognizers) {
      r.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final String raw = widget.text;
    final List<TextSpan> spans = <TextSpan>[];
    int cursor = 0;
    for (final RegExpMatch m in kUrlPattern.allMatches(raw)) {
      final String link = trimTrailingPunctuation(m.group(0)!);
      final int linkEnd = m.start + link.length;
      if (m.start > cursor) {
        spans.add(TextSpan(text: raw.substring(cursor, m.start)));
      }
      final TapGestureRecognizer r = TapGestureRecognizer()
        ..onTap = () {
          final BuildContext ctx = context;
          if (widget.onLinkTap != null) {
            widget.onLinkTap!(ctx, link);
          }
        };
      _recognizers.add(r);
      spans.add(TextSpan(
        text: link,
        style: widget.baseStyle.copyWith(
          color: const Color(0xFF1668DC),
          decoration: TextDecoration.underline,
        ),
        recognizer: r,
      ));
      cursor = linkEnd;
    }
    if (cursor < raw.length) {
      spans.add(TextSpan(text: raw.substring(cursor)));
    }
    return RichText(
      text: TextSpan(style: widget.baseStyle, children: spans),
    );
  }
}
