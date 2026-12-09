import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

/// 媒体稳定 path 持久映射（离线兜底专用，2026-12-10）
///
/// 表设计：单表 media_path_map(mediaKey TEXT PRIMARY KEY, stablePath TEXT,
/// updatedAt INT)，设备级单库 media_path_map.db（不按 uid 分库）。
/// - mediaKey 约定：帖子附件 = `post:<postId>:<index>`，裸 key（头像/群聊）=
///   `key:<原始 ossKey>`
/// - stablePath：经 MediaSignCache._mapRenderUrl 剥离签名 query 后的稳定渲染
///   URL（`https://img.idalanhai.com/<path>`）——**不含任何时效签名参数**，
///   无 token 泄露风险；OSS path 本身即公开形态，与磁盘缓存 key 同一字面
/// - 用途仅限离线兜底：在线仍走 media/sign 原链路，本表只在签名请求网络失败
///   时读取；磁盘缓存文件不存在（从未加载/已被淘汰）→ 惰性删除映射 + 返回 null
/// - 全方法吞错（best-effort）：持久化故障不得影响在线主链路渲染
class MediaPathMapDb {
  MediaPathMapDb._();

  static final MediaPathMapDb instance = MediaPathMapDb._();

  Database? _db;

  Future<Database> _open() async {
    if (_db != null) return _db!;
    final dir = await getApplicationDocumentsDirectory();
    final Database db = await openDatabase(
      '${dir.path}/media_path_map.db',
      version: 1,
      onCreate: (Database d, int v) async {
        await d.execute('''
          CREATE TABLE media_path_map(
            mediaKey   TEXT PRIMARY KEY,
            stablePath TEXT NOT NULL,
            updatedAt  INTEGER NOT NULL
          )
        ''');
      },
    );
    _db = db;
    return db;
  }

  /// 单条 upsert（INSERT OR REPLACE，刷新 updatedAt）
  Future<void> upsert(String mediaKey, String stablePath) async {
    if (mediaKey.isEmpty || stablePath.isEmpty) return;
    try {
      final Database db = await _open();
      await db.insert(
        'media_path_map',
        <String, Object?>{
          'mediaKey': mediaKey,
          'stablePath': stablePath,
          'updatedAt': DateTime.now().millisecondsSinceEpoch,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (_) {
      // best-effort：写失败不影响在线链路（下次在线重新写入）
    }
  }

  /// 离线查表：返回稳定 path（无映射/表不可用 → null）
  Future<String?> stablePathOf(String mediaKey) async {
    if (mediaKey.isEmpty) return null;
    try {
      final Database db = await _open();
      final List<Map<String, Object?>> rows = await db.query(
        'media_path_map',
        columns: <String>['stablePath'],
        where: 'mediaKey = ?',
        whereArgs: <Object>[mediaKey],
        limit: 1,
      );
      if (rows.isEmpty) return null;
      return rows.first['stablePath'] as String?;
    } catch (_) {
      return null;
    }
  }

  /// 惰性清理：读到的映射对应磁盘缓存已不存在时删除该条（不主动扫全表）
  Future<void> delete(String mediaKey) async {
    if (mediaKey.isEmpty) return;
    try {
      final Database db = await _open();
      await db.delete(
        'media_path_map',
        where: 'mediaKey = ?',
        whereArgs: <Object>[mediaKey],
      );
    } catch (_) {}
  }
}
