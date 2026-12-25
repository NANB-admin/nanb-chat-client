import '../../../features/chat/models/topic.dart';
import '../codecs/topic_row_codec.dart';
import 'web_table.dart';

/// `topics` table logic.
class TopicStore {
  TopicStore(this._table);

  final WebTable _table;

  List<Topic> forConversation(String conversationId) => [
        for (final row in _table.rows)
          if (row['conversation_id'] == conversationId)
            TopicRowCodec.decode(row),
      ];

  void upsert(Topic topic) => _table.put(
      '${topic.conversationId}\u0000${topic.id}', TopicRowCodec.encode(topic));

  void deleteForConversation(String conversationId) {
    for (final topic in forConversation(conversationId)) {
      _table.remove('$conversationId\u0000${topic.id}');
    }
  }
}
