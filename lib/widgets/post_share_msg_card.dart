import 'package:flutter/material.dart';

import '../pages/cloud_post_detail_page.dart';
import '../services/chat_link_util.dart';
import '../services/cloud_api.dart';
import '../services/cloud_models.dart';
import '../theme/colors.dart';
import 'alert_toast.dart';

/// 帖子分享消息卡片（v3.x：私信/群聊共用）
///
/// 识别约定：文本消息首行以【航海日志分享】开头（ShareSheet.shareTextOf
/// 统一生成：标题行 + 可选简介行 + 帖子链接行）。
/// 点击卡片或消息内链接 → App 内拉详情打开（openExternalLink 的
/// idalanhai.top/post/* 拦截同口径）；加载失败 toast 不崩溃。
class PostShareMsgCard extends StatelessWidget {
  const PostShareMsgCard({super.key, required this.content, this.textColor});

  /// 消息原文（含【航海日志分享】前缀）
  final String content;

  /// 标题文字色（对齐所在气泡文字色：己方金气泡/对方浅米气泡）
  final Color? textColor;

  static const String kPrefix = '【航海日志分享】';

  /// 是否帖子分享消息（首行前缀判定）
  static bool isPostShareText(String content) => content.startsWith(kPrefix);

  /// 从消息文本解析帖子 id（找不到返回 null）
  static int? postIdOf(String content) {
    final m = kPostLinkPattern.firstMatch(content);
    if (m == null) return null;
    return int.tryParse(m.group(1)!);
  }

  /// 标题 = 前缀后到首个换行；简介 = 链接行之前的其余行
  (String, String) get _parts {
    final rest = content.substring(kPrefix.length);
    final linkMatch = kPostLinkPattern.firstMatch(rest);
    final bodyPart = linkMatch != null ? rest.substring(0, linkMatch.start) : rest;
    final lines = bodyPart.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
    final title = lines.isEmpty ? '航海日志' : lines.first;
    final excerpt = lines.length > 1 ? lines.sublist(1).join(' ') : '';
    return (title, excerpt);
  }

  Future<void> _open(BuildContext context) async {
    final int? postId = postIdOf(content);
    if (postId == null) return;
    try {
      final CloudPost post =
          await CloudApi.instance.fetchPostDetail(postId).timeout(const Duration(seconds: 12));
      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true)
          .push(MaterialPageRoute(builder: (_) => CloudPostDetailPage(post: post)));
    } catch (_) {
      if (context.mounted) showAlertToast(context, '帖子加载失败，请稍后重试');
    }
  }

  @override
  Widget build(BuildContext context) {
    final (String title, String excerpt) = _parts;
    final Color base = textColor ?? AppColors.ink;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _open(context),
        borderRadius: BorderRadius.circular(8),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 230),
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.sailing, size: 13, color: base.withValues(alpha: 0.8)),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text('航海日志分享',
                        style: TextStyle(
                            color: base.withValues(alpha: 0.7),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
              const SizedBox(height: 3),
              Text(title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: base, fontSize: 14, fontWeight: FontWeight.w700, height: 1.3)),
              if (excerpt.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(excerpt,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: base.withValues(alpha: 0.85), fontSize: 12, height: 1.4)),
              ],
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.open_in_new, size: 11, color: base.withValues(alpha: 0.6)),
                  const SizedBox(width: 3),
                  Text('点击打开查看',
                      style: TextStyle(
                          color: base.withValues(alpha: 0.6), fontSize: 10.5)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
