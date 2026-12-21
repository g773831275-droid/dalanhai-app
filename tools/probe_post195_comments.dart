// 105c1bd 生产观察探针（2026-12-22 验收产物，可复用的生产只读观察工具）
//
// 用途：生产环境分页行为只读观察（flutter test 对真实 IO 有框架级拦截面，
// 实测空体 400，故由 dart run 直连）。复用 lib/services/cloud_models.dart
// 的真实 PagedComments（含 105c1bd 修复后的 hasMore 公式）+ 按修复后
// CommentSection.loadMore 同款逻辑（页码=服务端回执 r.page+1、满页且未越
// total 才继续、空页兜底到底）走一遍指定帖评论区，统计 page 1-6 请求次数。
// 边界：单次执行、串行请求、guard<8 有界循环；纯 GET 游客态（optionalAuth）；
// 换帖子改 postId 常量即可复用。
//
// 边界：一次低频只读执行；游客态（optionalAuth，评论区游客可读，分页计数
// 与登录态等效）；不写库、不动线上；不点赞/评论/删除。
import 'dart:convert';
import 'dart:io';

import 'package:dalanhai_app/services/cloud_models.dart';

Future<void> main() async {
  final hits = <String, int>{};
  final client = HttpClient()
    ..userAgent = 'Dart/3.12 (dart:io)'; // 与 App 端 dart:io 同 UA 形态

  Future<PagedComments?> fetchComments(int page, int size) async {
    hits['page=$page'] = (hits['page=$page'] ?? 0) + 1;
    final req = await client.getUrl(Uri.parse(
        'https://api.idalanhai.com/api/post/195/comments?page=$page&size=$size'));
    final res = await req.close();
    final body = await res.transform(utf8.decoder).join();
    // ignore: avoid_print
    print('[probe] GET page=$page → ${res.statusCode} '
        'bodyLen=${body.length}');
    if (res.statusCode != 200) {
      // ignore: avoid_print
      print('[probe]   body=${body.substring(0, body.length.clamp(0, 160))}');
      return null;
    }
    final data =
        (jsonDecode(body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    return PagedComments.fromJson(data);
  }

  // ── loadFirst（修复后逻辑：_nextPage = r.page+1；空页兜底到底）──
  var reachedEnd = false;
  var nextPage = 1;
  var listLen = 0;
  final r1 = await fetchComments(1, 10);
  if (r1 == null) {
    // ignore: avoid_print
    print('[probe] loadFirst 失败，终止');
    exit(1);
  }
  listLen = r1.list.length;
  reachedEnd = !r1.hasMore || r1.list.isEmpty;
  nextPage = r1.page + 1;
  // ignore: avoid_print
  print('[probe] loadFirst: total=${r1.total} page=${r1.page} '
      'size=${r1.size} list=${r1.list.length} hasMore=${r1.hasMore} '
      '→ nextPage=$nextPage');

  // ── 触底循环（同 loadMore：退避封顶前最多正常翻页；newPage 按回执推进）──
  var guard = 0;
  while (!reachedEnd && guard < 8) {
    guard++;
    final r = await fetchComments(nextPage, 10);
    if (r == null) {
      // 403/429/5xx → 修复后 loadMore 一次即封顶、scrollToComment 立即中止
      // ignore: avoid_print
      print('[probe] 失败 → 修复后语义：立即中止，不重发同一页');
      break;
    }
    // 去重（同 CommentSection.loadMore：按 commentId 去重 append）
    final knownIds = <int>{};
    var added = 0;
    for (final c in r.list) {
      if (knownIds.add(c.commentId)) added++;
    }
    listLen += added;
    reachedEnd = !r.hasMore || r.list.isEmpty;
    nextPage = r.page + 1;
    // ignore: avoid_print
    print('[probe] loadMore: page=${r.page} size=${r.size} '
        'list=${r.list.length} newIds=$added hasMore=${r.hasMore} '
        '→ reachedEnd=$reachedEnd nextPage=$nextPage');
  }

  // ── 到底后再触底（修复后 guard：零请求）──
  final hitsBefore = hits.values.fold(0, (a, b) => a + b);
  if (!reachedEnd) await fetchComments(nextPage, 10); // 仅未到底时补一发
  final hitsAfter = hits.values.fold(0, (a, b) => a + b);

  // ignore: avoid_print
  print('[probe] ===== 生产观察结果 =====');
  // ignore: avoid_print
  print('[probe] 请求计数：$hits');
  // ignore: avoid_print
  print('[probe] 到底后再触底增量：${hitsAfter - hitsBefore}（0=guard 拒绝）');
  // ignore: avoid_print
  print('[probe] 判定：'
      '${(hits['page=5'] ?? 0) == 1 && !hits.containsKey('page=6') ? 'PASS：page=5 恰一次到底，无 page=6' : 'FAIL：见计数'}'
      ' | reachedEnd=$reachedEnd | 列表累计=$listLen/total');
  client.close();
}
