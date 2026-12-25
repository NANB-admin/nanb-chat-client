import '../../../features/chat/models/field_version.dart';
import '../../../features/chat/models/topic_placement.dart';

/// [TopicPlacement] <-> the `topic_id` / `topic_t` / `topic_d` columns, shared
/// by the SQL and web databases.
abstract final class PlacementRowCodec {
  static Map<String, Object?> encode(TopicPlacement p) => {
        'topic_id': p.topicId,
        'topic_t': p.version?.timestampMs,
        'topic_d': p.version?.deviceId,
      };

  static TopicPlacement decode(Map<String, Object?> row) {
    final topicId = row['topic_id'] as String?;
    final timestampMs = row['topic_t'] as int?;
    final deviceId = row['topic_d'] as String?;
    return TopicPlacement(
      topicId,
      timestampMs == null || deviceId == null
          ? null
          : FieldVersion(timestampMs, deviceId),
    );
  }
}
