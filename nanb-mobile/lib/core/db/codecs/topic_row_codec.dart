import '../../../features/chat/models/field_version.dart';
import '../../../features/chat/models/topic.dart';

/// [Topic] <-> `topics` row, shared by the SQL and web databases.
abstract final class TopicRowCodec {
  static Map<String, Object?> encode(Topic t) => {
        'id': t.id,
        'conversation_id': t.conversationId,
        'name': t.name,
        'created_by': t.createdByAccountId,
        'archived': t.archived ? 1 : 0,
        'deleted': t.deleted ? 1 : 0,
        'version_t': t.version.timestampMs,
        'version_d': t.version.deviceId,
      };

  static Topic decode(Map<String, Object?> row) => Topic(
        id: row['id'] as String,
        conversationId: row['conversation_id'] as String,
        name: row['name'] as String,
        createdByAccountId: row['created_by'] as String,
        archived: row['archived'] == 1,
        deleted: row['deleted'] == 1,
        version: FieldVersion(
            row['version_t'] as int, row['version_d'] as String),
      );
}
