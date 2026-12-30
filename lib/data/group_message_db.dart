import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../services/cloud_models.dart';

/// 群聊消息本地 SQLite 持久化（v2.9.14 群聊完整档 v1）
///
/// 库设计（新建，不复用任何现有表；对应任务书表1/表2）：
/// - 表1 messages：append-only 消息表，msg_id（服务端全局自增）直接作主键，
///   跨群唯一；无撤回无删除，本期不加 deleted_at（未来加撤回再补列）。
/// - 表2 group_meta：群元信息/游标表，last_msg_id = 本地已存最大 msg_id 水位。
/// ⚠️ group_id 用 TEXT：服务端 group_id 是 'g001'~'g006' 字符串
///   （groups.group_id TEXT PRIMARY KEY），任务书写的 INTEGER 已按事实纠正。
/// 账号隔离：**按 uid 分库**（文件名 `group_chat_<uid>.db`）——换账号天然隔离
/// 零串号；登出不删文件，同 uid 重登/杀进程重进直接命中本地缓存秒渲染。
///
/// 软上限：本期不做每群 500 条清理，防无限膨胀留 TODO（按最旧删除）。
class GroupMessageDb {
  GroupMessageDb._();

  static final GroupMessageDb instance = GroupMessageDb._();

  Database? _db;
  int? _uid;

  Future<Database> _open(int uid) async {
    if (_db != null && _uid == uid) return _db!;
    await _db?.close();
    _db = null;
    _uid = null;
    final dir = await getApplicationDocumentsDirectory();
    final Database db = await openDatabase(
      '${dir.path}/group_chat_$uid.db',
      version: 3,
      onCreate: (Database d, int v) async {
        await d.execute('''
          CREATE TABLE messages(
            msg_id        INTEGER PRIMARY KEY,
            group_id      TEXT NOT NULL,
            sender_uid    INTEGER NOT NULL,
            sender_name   TEXT,
            sender_avatar TEXT,
            sender_closed INTEGER DEFAULT 0,
            content       TEXT,
            msg_type      TEXT DEFAULT 'text',
            created_at    INTEGER NOT NULL,
            reply_to_msg_id INTEGER,
            revoked_at    INTEGER
          )
        ''');
        await d.execute(
            'CREATE INDEX idx_msg_group ON messages(group_id, msg_id)');
        await d.execute('''
          CREATE TABLE group_meta(
            group_id     TEXT PRIMARY KEY,
            group_name   TEXT,
            last_msg_id  INTEGER DEFAULT 0,
            last_content TEXT,
            last_at      INTEGER,
            updated_at   INTEGER,
            last_event_id INTEGER
          )
        ''');
        // v2.9.16 阶段 4 预建：仅自己可见删除的本地隐藏表（服务端不动，他人端不受影响）
        await d.execute('''
          CREATE TABLE IF NOT EXISTS hidden_messages(
            msg_id    INTEGER PRIMARY KEY,
            group_id  TEXT NOT NULL,
            hidden_at INTEGER NOT NULL
          )
        ''');
      },
      onUpgrade: (Database d, int oldV, int newV) async {
        // v1 → v2：补列 + 建隐藏表（ALTER 幂等追加，旧消息历史不丢）。
        // ⚠️ 列名必须用 PRAGMA table_info 直取——旧实现 query(limit:0) 恒返回
        // 空行集，cols.first 必抛 StateError → openDatabase 失败 → 从 2.0.3
        // 升级的设备本地库全废（2026-12-10 实锤，sqflite_ffi 三场景复现）。
        if (oldV < 2) {
          final info = await d.rawQuery('PRAGMA table_info(messages)');
          final names =
              info.map((r) => r['name'] as String).toSet();
          if (!names.contains('reply_to_msg_id')) {
            await d.execute('ALTER TABLE messages ADD COLUMN reply_to_msg_id INTEGER');
          }
          if (!names.contains('revoked_at')) {
            await d.execute('ALTER TABLE messages ADD COLUMN revoked_at INTEGER');
          }
          await d.execute('''
            CREATE TABLE IF NOT EXISTS hidden_messages(
              msg_id    INTEGER PRIMARY KEY,
              group_id  TEXT NOT NULL,
              hidden_at INTEGER NOT NULL
            )
          ''');
        }
        // v2 → v3：group_meta 补事件流游标列（v2.9.22，ALTER 幂等追加）
        if (oldV < 3) {
          final metaInfo = await d.rawQuery('PRAGMA table_info(group_meta)');
          final metaNames = metaInfo.map((r) => r['name'] as String).toSet();
          if (!metaNames.contains('last_event_id')) {
            await d.execute(
                'ALTER TABLE group_meta ADD COLUMN last_event_id INTEGER');
          }
        }
      },
    );
    _db = db;
    _uid = uid;
    return db;
  }

  /// 读某群最新 [limit] 条（时间正序返回）。uid<=0 视为无登录态，返回空。
  /// 阶段4：排除本地隐藏（仅自己可见删除）的消息，重进不复活。
  Future<List<CloudGroupMessage>> loadLatest(int uid, String groupId,
      {int limit = 20}) async {
    if (uid <= 0) return const [];
    final Database db = await _open(uid);
    final List<Map<String, Object?>> rows = await db.query(
      'messages',
      where: 'group_id = ? AND msg_id NOT IN '
          '(SELECT msg_id FROM hidden_messages WHERE group_id = ?)',
      whereArgs: <Object>[groupId, groupId],
      orderBy: 'msg_id DESC',
      limit: limit,
    );
    return rows.map(_fromRow).toList().reversed.toList();
  }

  /// 本地最旧 msg_id（>0；空表返回 null）——上拉历史的 before 游标
  Future<int?> oldestMsgId(int uid, String groupId) async {
    if (uid <= 0) return null;
    final Database db = await _open(uid);
    final List<Map<String, Object?>> r = await db.rawQuery(
      'SELECT MIN(msg_id) AS m FROM messages WHERE group_id = ? AND msg_id > 0',
      <Object>[groupId],
    );
    final Object? v = r.isEmpty ? null : r.first['m'];
    return (v is num) ? v.toInt() : null;
  }

  /// v3.x gap 修复：本地最大 msg_id（>0；空表返回 null）——轮询增量拉新的
  /// since 游标真源。读 messages 表 MAX 而非 group_meta.last_msg_id：
  /// upsertAll 写的是「本批最大」，上拉历史批次会把它覆盖变小。
  /// 杀后台重进后从本地库恢复水位，断线堆积 >limit 条也能按游标补齐。
  Future<int?> maxMsgId(int uid, String groupId) async {
    if (uid <= 0) return null;
    final Database db = await _open(uid);
    final List<Map<String, Object?>> r = await db.rawQuery(
      'SELECT MAX(msg_id) AS m FROM messages WHERE group_id = ? AND msg_id > 0',
      <Object>[groupId],
    );
    final Object? v = r.isEmpty ? null : r.first['m'];
    return (v is num) ? v.toInt() : null;
  }

  /// 批量 upsert（INSERT OR REPLACE，已存在则跳过性覆盖，不产生重复），
  /// 并顺手维护 group_meta 水位（last_msg_id/last_content/last_at/updated_at）。
  Future<void> upsertAll(int uid, List<CloudGroupMessage> msgs) async {
    if (uid <= 0 || msgs.isEmpty) return;
    final Database db = await _open(uid);
    final String groupId = msgs.first.groupId;
    final Batch batch = db.batch();
    for (final CloudGroupMessage m in msgs) {
      batch.insert(
        'messages',
        <String, Object?>{
          'msg_id': m.msgId,
          'group_id': m.groupId,
          'sender_uid': m.senderUid,
          'sender_name': m.senderName,
          'sender_avatar': m.senderAvatar,
          'sender_closed': m.senderClosed ? 1 : 0,
          'content': m.content,
          'msg_type': m.msgType,
          'created_at': m.createdAt,
          'reply_to_msg_id': m.replyToMsgId,
          'revoked_at': m.revokedAt,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    // 水位 = 本批最大 msg_id 那条（群列表 lastContent 未来落库可用）
    CloudGroupMessage newest = msgs.first;
    for (final CloudGroupMessage m in msgs) {
      if (m.msgId > newest.msgId) newest = m;
    }
    batch.insert(
      'group_meta',
      <String, Object?>{
        'group_id': groupId,
        'last_msg_id': newest.msgId,
        'last_content': newest.content,
        'last_at': newest.createdAt,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await batch.commit(noResult: true);
    // 阶段4：轮询/回执把隐藏消息又 upsert 回来 → 立即按隐藏表清除，防复活
    try {
      await db.execute(
        'DELETE FROM messages WHERE msg_id IN '
        '(SELECT msg_id FROM hidden_messages WHERE group_id = ?)',
        <Object>[groupId],
      );
    } catch (_) {}
    // TODO(v2): 每群软上限 500 条，超出按 msg_id 最旧删除，防本地库无限膨胀
  }

  /// 发送回执单条落库（回执必含服务端 msg_id/created_at，保证退出重进不丢）
  Future<void> upsertOne(int uid, CloudGroupMessage m) =>
      upsertAll(uid, <CloudGroupMessage>[m]);

  /// 阶段4 仅自己可见删除：写本地隐藏表（服务端不动、他人端不受影响）。
  /// 消息行同时从 messages 表移除（内存列表由调用方移除）。
  Future<void> hideMessage(int uid, int msgId, String groupId) async {
    if (uid <= 0 || msgId <= 0) return;
    final Database db = await _open(uid);
    await db.insert(
      'hidden_messages',
      <String, Object?>{
        'msg_id': msgId,
        'group_id': groupId,
        'hidden_at': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    await db.execute(
      'DELETE FROM messages WHERE msg_id = ?',
      <Object>[msgId],
    );
  }

  /// 阶段4：某群的本地隐藏 msg_id 集合（供轮询合并时内存过滤，防复活）
  Future<Set<int>> hiddenIds(int uid, String groupId) async {
    if (uid <= 0) return <int>{};
    final Database db = await _open(uid);
    final List<Map<String, Object?>> rows = await db.query(
      'hidden_messages',
      columns: <String>['msg_id'],
      where: 'group_id = ?',
      whereArgs: <Object>[groupId],
    );
    return rows
        .map((r) => (r['msg_id'] as num).toInt())
        .toSet();
  }

  // ── v2.9.22 群事件流：游标存取 + 事件消费落库 ──────────────────

  /// 事件消费游标（last_event_id；null = 该群从未消费过事件 → 客户端从 0 起步）
  Future<int?> eventCursor(int uid, String groupId) async {
    if (uid <= 0) return null;
    final Database db = await _open(uid);
    final List<Map<String, Object?>> rows = await db.query(
      'group_meta',
      columns: <String>['last_event_id'],
      where: 'group_id = ?',
      whereArgs: <Object>[groupId],
    );
    if (rows.isEmpty) return null;
    final Object? v = rows.first['last_event_id'];
    return (v is num) ? v.toInt() : null;
  }

  /// 推进事件游标（消费完一批后调用；落 group_meta.last_event_id）
  Future<void> setEventCursor(int uid, String groupId, int eventId) async {
    if (uid <= 0) return;
    final Database db = await _open(uid);
    await db.execute(
      'UPDATE group_meta SET last_event_id = ? WHERE group_id = ?',
      <Object>[eventId, groupId],
    );
  }

  /// revoke 事件落库：原文清空 + 置 revoked_at（与撤回回执同口径，墓碑渲染）
  Future<void> markRevoked(int uid, int msgId, int revokedAt) async {
    if (uid <= 0 || msgId <= 0) return;
    final Database db = await _open(uid);
    await db.execute(
      "UPDATE messages SET content = '', revoked_at = ? WHERE msg_id = ?",
      <Object>[revokedAt, msgId],
    );
  }

  /// delete 事件落库：本地行直接移除（服务端物理删除的下发口径）
  Future<void> deleteLocalMessage(int uid, int msgId) async {
    if (uid <= 0 || msgId <= 0) return;
    final Database db = await _open(uid);
    await db.execute(
      'DELETE FROM messages WHERE msg_id = ?',
      <Object>[msgId],
    );
  }

  static CloudGroupMessage _fromRow(Map<String, Object?> r) {
    return CloudGroupMessage(
      msgId: (r['msg_id'] as num).toInt(),
      groupId: (r['group_id'] as String?) ?? '',
      senderUid: (r['sender_uid'] as num?)?.toInt() ?? 0,
      senderName: ((r['sender_name'] as String?) ?? '').trim().isNotEmpty
          ? (r['sender_name'] as String)
          : '船长${(r['sender_uid'] as num?)?.toInt() ?? 0}',
      senderAvatar: r['sender_avatar'] as String?,
      senderClosed: ((r['sender_closed'] as num?)?.toInt() ?? 0) == 1,
      content: (r['content'] as String?) ?? '',
      msgType: (r['msg_type'] as String?) ?? 'text',
      createdAt: (r['created_at'] as num?)?.toInt() ?? 0,
      replyToMsgId: (r['reply_to_msg_id'] as num?)?.toInt(),
      revokedAt: (r['revoked_at'] as num?)?.toInt(),
    );
  }
}
