import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';

import '../pages/cloud_post_detail_page.dart';
import '../services/cloud_api.dart';
import '../services/cloud_models.dart';
import '../widgets/alert_toast.dart';

/// 帖子深度链接处理（v3.x：`grandblue://post/<id>`）
///
/// 来源：官网落地页（GET idalanhai.top/post/:id）唤起尝试 / 浏览器 scheme 跳转。
/// 冷启动（initialLink）与热启动（stream）统一接管；解析成功 →
/// 拉详情 → 根导航 push CloudPostDetailPage；失败 toast 不崩溃。
class PostDeepLinkHandler {
  PostDeepLinkHandler._();

  static final PostDeepLinkHandler instance = PostDeepLinkHandler._();

  StreamSubscription<Uri>? _sub;
  bool _initialHandled = false;

  GlobalKey<NavigatorState>? _navKey;

  /// 在根组件 initState 后调用（传入 MaterialApp 注入的 navigatorKey）
  void start(GlobalKey<NavigatorState> navigatorKey) {
    _navKey = navigatorKey;
    if (_sub != null) return;
    final AppLinks links = AppLinks();
    // 冷启动：App 未运行时经链接拉起
    unawaited(() async {
      try {
        final Uri? initial = await links.getInitialLink();
        if (initial != null && !_initialHandled) {
          _initialHandled = true;
          await _open(initial);
        }
      } catch (_) {
        // 链接解析异常静默
      }
    }());
    // 热启动：App 在前台/后台收到新链接
    _sub = links.uriLinkStream.listen(
      (Uri uri) => _open(uri),
      onError: (_) {},
    );
  }

  Future<void> _open(Uri uri) async {
    final int? postId = postIdFromUri(uri);
    if (postId == null) return;
    final BuildContext? ctx = _navKey?.currentContext;
    if (ctx == null) return;
    try {
      final CloudPost post =
          await CloudApi.instance.fetchPostDetail(postId).timeout(const Duration(seconds: 12));
      if (!ctx.mounted) return;
      Navigator.of(ctx, rootNavigator: true)
          .push(MaterialPageRoute(builder: (_) => CloudPostDetailPage(post: post)));
    } catch (_) {
      if (ctx.mounted) showAlertToast(ctx, '帖子加载失败，请检查网络后重试');
    }
  }

  /// `grandblue://post/<id>` 解析；非帖子链接返回 null
  static int? postIdFromUri(Uri uri) {
    if (uri.scheme != 'grandblue') return null;
    if (uri.host != 'post') return null;
    return int.tryParse(uri.pathSegments.firstOrNull ?? '');
  }

  void dispose() {
    _sub?.cancel();
    _sub = null;
  }
}
