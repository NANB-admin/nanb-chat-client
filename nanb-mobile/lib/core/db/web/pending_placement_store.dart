import '../../../features/chat/models/pending_placement.dart';
import '../codecs/pending_placement_row_codec.dart';
import 'web_table.dart';

/// `pending_placements` table logic.
class PendingPlacementStore {
  PendingPlacementStore(this._table);

  final WebTable _table;

  static String _key(String conversationId, String clientMsgId) =>
      '$conversationId\u0000$clientMsgId';

  void save(PendingPlacement p) => _table.put(
      _key(p.conversationId, p.clientMsgId), PendingPlacementRowCodec.encode(p));

  PendingPlacement? take(String conversationId, String clientMsgId) {
    final key = _key(conversationId, clientMsgId);
    final row = _table.get(key);
    if (row == null) return null;
    _table.remove(key);
    return PendingPlacementRowCodec.decode(row);
  }

  void deleteForConversation(String conversationId) {
    final doomed = [
      for (final row in _table.rows)
        if (row['conversation_id'] == conversationId)
          _key(conversationId, row['client_msg_id'] as String),
    ];
    doomed.forEach(_table.remove);
  }
}
