import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../pages/share_target_picker_page.dart';
import '../services/cloud_models.dart';
import '../theme/colors.dart';
import 'alert_toast.dart';

/// 航海日志帖子分享面板（v3.x：借鉴小红书笔记分享弹窗结构）
///
/// - 底部上滑弹出，圆角 + 遮罩，深色主题与项目弹窗统一
/// - 无「分享对象选择」第一行
/// - 渠道行固定顺序（从左到右，需求硬编码）：
///   私信好友、群聊（App 内真实打通：跳选择页发送）
///   → 微信好友、朋友圈、QQ 好友、QQ 空间、微博（仅 UI 占位，
///   点击轻提示「正在开发中」；二期接 SDK 后替换 [ShareSheet._onChannelTap] 即可）
/// - 功能按钮区：复制链接、生成分享图（真实功能）
class ShareSheet extends StatelessWidget {
  const ShareSheet({super.key, required this.post, required this.onGenerateImage});

  final CloudPost post;
  final VoidCallback onGenerateImage;

  /// 复制链接显隐开关（2026-12-27 隐藏：落地页体验不完善——微信内无法稳定
  /// 唤起 App、iOS scheme 异常；等帖子网页版 + Universal Link 整套做好后
  /// 置 true 重新放开，UI 无需改动）
  static const bool kCopyLinkEnabled = false;

  /// 帖子分享标题（与分享图同口径：正文首行 ≤24 字截断）
  static String titleOf(CloudPost post) {
    final first = post.content
        .split('\n')
        .firstWhere((l) => l.trim().isNotEmpty, orElse: () => '');
    final t = first.trim();
    if (t.isEmpty) return '船长${post.author.uid}的航海日志';
    return t.length > 24 ? '${t.substring(0, 24)}…' : t;
  }

  /// 帖子分享简介（首行之外正文 ≤80 字；无正文复用标题）
  static String excerptOf(CloudPost post) {
    final lines = post.content.split('\n');
    final rest = lines.length > 1 ? lines.skip(1).join(' ').trim() : '';
    final s = rest.isEmpty ? post.content.trim() : rest;
    return s.length > 80 ? '${s.substring(0, 80)}…' : s;
  }

  /// 帖子链接（官网域名 + post 路由，落地页与深度链接统一走这里）
  static String postLink(int postId) => 'https://idalanhai.top/post/$postId';

  /// 私信/群聊发送文本（消息卡片识别约定：首行【航海日志分享】前缀；
  /// 接收端点击卡片/链接 → App 内打开帖子详情）
  static String shareTextOf(CloudPost post) {
    final excerpt = excerptOf(post);
    final brief = (excerpt.isNotEmpty && excerpt != titleOf(post)) ? '\n$excerpt' : '';
    return '【航海日志分享】${titleOf(post)}$brief\n${postLink(post.postId)}';
  }

  /// 渠道固定顺序（需求硬编码，不配置化）：
  /// App 内真实功能（私信好友/群聊）置左，外部渠道占位在后
  static const List<({String label, IconData icon, bool real})> _channels = [
    (label: '私信好友', icon: Icons.mail_outline, real: true),
    (label: '群聊', icon: Icons.groups_outlined, real: true),
    (label: '微信好友', icon: Icons.chat_bubble_outline, real: false),
    (label: '朋友圈', icon: Icons.public, real: false),
    (label: 'QQ 好友', icon: Icons.forum_outlined, real: false),
    (label: 'QQ 空间', icon: Icons.cloud_outlined, real: false),
    (label: '微博', icon: Icons.alternate_email, real: false),
  ];

  /// 复制文本（需求格式：标题+链接一行，次行推广语）
  String get _copyText =>
      '${titleOf(post)} ${postLink(post.postId)}\n复制后前往【大蓝海】，好内容不容错过！';

  Future<void> _copyLink(BuildContext context) async {
    try {
      await Clipboard.setData(ClipboardData(text: _copyText));
      if (context.mounted) {
        Navigator.pop(context);
        showSuccessToast(context, '链接已复制，可粘贴到微信发送');
      }
    } catch (_) {
      if (context.mounted) showAlertToast(context, '复制失败，请稍后重试');
    }
  }

  /// 占位渠道点击：不做跳转/分享逻辑，仅轻提示。
  /// 二期接 SDK 后仅需替换本方法（UI 零改动）。
  void _onChannelTap(BuildContext context, String label) {
    Navigator.pop(context);
    showSuccessToast(context, '该渠道分享正在开发中，敬请期待');
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Container(
        decoration: const BoxDecoration(
          color: AppColors.cardSolid,
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 标题行 + 关闭
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('分享至',
                      style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w700)),
                  _roundClose(context),
                ],
              ),
              const SizedBox(height: 16),
              // 渠道行（横向滚动排布，顺序严格固定）
              SizedBox(
                height: 76,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _channels.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 18),
                  itemBuilder: (_, int i) {
                    final c = _channels[i];
                    return _ChannelItem(
                      icon: c.icon,
                      label: c.label,
                      onTap: () {
                        if (c.real) {
                          // App 内真实分享：私信好友（i=0）/ 群聊（i=1）
                          Navigator.pop(context);
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => ShareTargetPickerPage(
                                post: post,
                                mode: i == 0
                                    ? ShareTargetMode.dmFriends
                                    : ShareTargetMode.groups,
                              ),
                            ),
                          );
                        } else {
                          _onChannelTap(context, c.label);
                        }
                      },
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              // 分隔线（功能按钮区独立成区）
              Divider(height: 1, color: AppColors.cardBorder),
              const SizedBox(height: 12),
              // 功能按钮区：复制链接（kCopyLinkEnabled 控制，当前隐藏）、生成分享图
              Row(
                children: [
                  if (kCopyLinkEnabled) ...[
                    Expanded(
                      child: _FuncButton(
                        icon: Icons.link,
                        label: '复制链接',
                        onTap: () => _copyLink(context),
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: _FuncButton(
                      icon: Icons.image_outlined,
                      label: '生成分享图',
                      onTap: () {
                        Navigator.pop(context);
                        onGenerateImage();
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
            ],
          ),
        ),
      ),
    );
  }

  Widget _roundClose(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.pop(context),
      child: const Icon(Icons.close, size: 22, color: AppColors.textSecondary),
    );
  }
}

/// 渠道条目：圆形底 + 线条图标 + 下方文字（统一线条风格，正常可点击态）
class _ChannelItem extends StatelessWidget {
  const _ChannelItem({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: 52,
        child: Column(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: AppColors.card,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.cardBorder),
              ),
              child: Icon(icon, size: 22, color: AppColors.textPrimary),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.textSecondary, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}

/// 功能按钮（对齐项目标准按钮：深色底 + 金色描边 + 金字）
class _FuncButton extends StatelessWidget {
  const _FuncButton({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 44,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.goldHalf),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: AppColors.gold),
              const SizedBox(width: 8),
              Text(label,
                  style: const TextStyle(
                      color: AppColors.gold,
                      fontSize: 14,
                      fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }
}

/// 唤起分享面板（详情页转发入口统一走这里）
Future<void> showShareSheet(
  BuildContext context, {
  required CloudPost post,
  required VoidCallback onGenerateImage,
}) {
  return showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => ShareSheet(post: post, onGenerateImage: onGenerateImage),
  );
}
