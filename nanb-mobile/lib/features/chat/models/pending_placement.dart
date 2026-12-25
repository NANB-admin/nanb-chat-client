import 'package:flutter/foundation.dart';

import 'topic_placement.dart';

/// A move that arrived before its message did, held until the message arrives.
@immutable
class PendingPlacement {
  const PendingPlacement({
    required this.conversationId,
    required this.clientMsgId,
    required this.placement,
  });

  final String conversationId;
  final String clientMsgId;
  final TopicPlacement placement;

  @override
  bool operator ==(Object other) =>
      other is PendingPlacement &&
      other.conversationId == conversationId &&
      other.clientMsgId == clientMsgId &&
      other.placement == placement;

  @override
  int get hashCode => Object.hash(conversationId, clientMsgId, placement);
}
