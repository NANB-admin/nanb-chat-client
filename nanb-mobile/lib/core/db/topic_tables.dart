import 'package:sqflite_sqlcipher/sqflite.dart';

import '../../features/chat/models/pending_placement.dart';
import '../../features/chat/models/topic.dart';
import 'codecs/pending_placement_row_codec.dart';
import 'codecs/topic_row_codec.dart';

/// The SQL `topics` and `pending_placements` tables (schema v35).
abstract final class TopicTables {
  static Future<void> create(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS topics (
        conversation_id TEXT NOT NULL,
        id TEXT NOT NULL,
        name TEXT NOT NULL,
        created_by TEXT NOT NULL,
        archived INTEGER NOT NULL DEFAULT 0,
        deleted INTEGER NOT NULL DEFAULT 0,
        version_t INTEGER NOT NULL,
        version_d TEXT NOT NULL,
        PRIMARY KEY (conversation_id, id)
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS pending_placements (
        conversation_id TEXT NOT NULL,
        client_msg_id TEXT NOT NULL,
        topic_id TEXT,
        topic_t INTEGER,
        topic_d TEXT,
        PRIMARY KEY (conversation_id, client_msg_id)
      )
    ''');
  }

  static Future<List<Topic>> load(Database db, String conversationId) async {
    final rows = await db.query('topics',
        where: 'conversation_id = ?', whereArgs: [conversationId]);
    return rows.map(TopicRowCodec.decode).toList();
  }

  static Future<void> upsert(Database db, Topic topic) => db.insert(
        'topics',
        TopicRowCodec.encode(topic),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

  static Future<void> savePending(Database db, PendingPlacement pending) =>
      db.insert(
        'pending_placements',
        PendingPlacementRowCodec.encode(pending),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

  static Future<PendingPlacement?> takePending(
      Database db, String conversationId, String clientMsgId) async {
    const where = 'conversation_id = ? AND client_msg_id = ?';
    final args = [conversationId, clientMsgId];
    final rows =
        await db.query('pending_placements', where: where, whereArgs: args);
    if (rows.isEmpty) return null;
    await db.delete('pending_placements', where: where, whereArgs: args);
    return PendingPlacementRowCodec.decode(rows.first);
  }

  static Future<void> deleteForConversation(
      Database db, String conversationId) async {
    for (final table in const ['topics', 'pending_placements']) {
      await db.delete(table,
          where: 'conversation_id = ?', whereArgs: [conversationId]);
    }
  }

  static Future<void> clear(Database db) async {
    await db.delete('topics');
    await db.delete('pending_placements');
  }
}
