import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// 搜索本地历史（feat(search-ui) v1）：
/// - 独立 SharedPreferences 键，不混入打卡数据 blob（dalanhai_v2）
/// - 只记录用户主动提交的查询；精选词点击 = 普通搜索，不写入
/// - 上限 10、去重置顶、可清空
class SearchHistory {
  SearchHistory._();

  static const String _kKey = 'dalanhai_search_history';
  static const int maxEntries = 10;

  static Future<List<String>> load() async {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString(_kKey);
    if (raw == null || raw.isEmpty) return const <String>[];
    try {
      final list = (jsonDecode(raw) as List<dynamic>)
          .map((e) => e.toString())
          .where((e) => e.trim().isNotEmpty)
          .toList();
      return list.take(maxEntries).toList(growable: false);
    } catch (_) {
      // 脏数据（手改/跨版本）静默丢弃，不抛错打断搜索
      return const <String>[];
    }
  }

  /// 用户主动提交查询后调用：去重置顶 + 截断上限。
  /// 返回更新后的历史（调用方直接用于刷新 UI）。
  static Future<List<String>> record(String query) async {
    final q = query.trim();
    if (q.isEmpty) return load();
    final old = await load();
    final next = <String>[q, ...old.where((e) => e != q)].take(maxEntries).toList();
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_kKey, jsonEncode(next));
    return next;
  }

  static Future<void> clear() async {
    final sp = await SharedPreferences.getInstance();
    await sp.remove(_kKey);
  }
}
