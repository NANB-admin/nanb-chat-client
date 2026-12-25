import '../../../features/chat/models/pending_placement.dart';
import 'placement_row_codec.dart';

/// [PendingPlacement] <-> `pending_placements` row, shared by the SQL and web
/// databases.
abstract final class PendingPlacementRowCodec {
  static Map<String, Object?> encode(PendingPlacement p) => {
        'conversation_id': p.conversationId,
        'client_msg_id': p.clientMsgId,
        ...PlacementRowCodec.encode(p.placement),
      };

  static PendingPlacement decode(Map<String, Object?> row) => PendingPlacement(
        conversationId: row['conversation_id'] as String,
        clientMsgId: row['client_msg_id'] as String,
        placement: PlacementRowCodec.decode(row),
      );
}
