import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/colors.dart';
import 'alert_toast.dart';

/// 航海日志帖子分享面板（v3.x：借鉴小红书笔记分享弹窗结构）
///
/// - 底部上滑弹出，圆角 + 遮罩，深色主题与项目弹窗统一
/// - 无「分享对象选择」第一行
/// - 第二行社交渠道固定顺序（从左到右）：微信好友、朋友圈、QQ 好友、
///   QQ 空间、微博、抖音 —— **仅 UI 占位**，本次不接任何第三方分享 SDK，
///   点击轻提示告知未开放
/// - 第三行独立功能按钮区：复制链接、生成分享图（真实功能）
class ShareSheet extends StatelessWidget {
  const ShareSheet({
    super.key,
    required this.postId,
    required this.onCopyLink,
    required this.onGenerateImage,
  });

  final int postId;
  final VoidCallback onCopyLink;
  final VoidCallback onGenerateImage;

  /// 渠道固定顺序（需求硬编码，不配置化）
  static const List<({String label, IconData icon})> _channels = [
    (label: '微信好友', icon: Icons.chat_bubble_outline),
    (label: '朋友圈', icon: Icons.public),
    (label: 'QQ 好友', icon: Icons.forum_outlined),
    (label: 'QQ 空间', icon: Icons.cloud_outlined),
    (label: '微博', icon: Icons.alternate_email),
    (label: '抖音', icon: Icons.music_note_outlined),
  ];

  /// 复制帖子链接（现有分享链接规则：官网域名 + post 路由）
  static String postLink(int postId) => 'https://idalanhai.top/post/$postId';

  Future<void> _copyLink(BuildContext context) async {
    try {
      await Clipboard.setData(ClipboardData(text: postLink(postId)));
      if (context.mounted) {
        Navigator.pop(context);
        showSuccessToast(context, '链接已复制');
      }
    } catch (_) {
      if (context.mounted) showAlertToast(context, '复制失败，请稍后重试');
    }
  }

  /// 渠道占位点击：二期接 SDK 后仅需替换本点击事件（UI 零改动）。
  /// 图标为正常可点击态（非灰色禁用），点击仅轻提示，不做跳转/分享逻辑。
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
              // 第二行：社交渠道（横向滚动排布，顺序严格固定）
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
                      onTap: () => _onChannelTap(context, c.label),
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              // 分隔线（功能按钮区独立成区）
              Divider(height: 1, color: AppColors.cardBorder),
              const SizedBox(height: 12),
              // 第三行：独立功能按钮区（仅复制链接、生成分享图）
              Row(
                children: [
                  Expanded(
                    child: _FuncButton(
                      icon: Icons.link,
                      label: '复制链接',
                      onTap: () => _copyLink(context),
                    ),
                  ),
                  const SizedBox(width: 12),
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

/// 渠道条目：圆形底 + 线条图标 + 下方文字（统一线条风格，仅占位）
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
  required int postId,
  required VoidCallback onGenerateImage,
}) {
  return showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => ShareSheet(
      postId: postId,
      onCopyLink: () {}, // 复制逻辑在面板内部完成（含 pop + toast）
      onGenerateImage: onGenerateImage,
    ),
  );
}
