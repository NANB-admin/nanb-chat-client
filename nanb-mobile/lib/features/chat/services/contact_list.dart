import '../models/conversation.dart';
import '../models/conversation_kind.dart';

/// The user's 1:1 contacts, derived from existing conversations: one per peer
/// account (the most recently active chat), ordered by display name. Blocked
/// peers and undecided message requests are not contacts.
List<Conversation> contactConversations(
  List<Conversation> conversations, {
  required String Function(Conversation) nameOf,
}) {
  final byPeer = <String, Conversation>{};
  for (final c in conversations) {
    if (c.kind != ConversationKind.oneToOne || c.blocked || c.pending) continue;
    final key = c.peerAccountId.isEmpty ? c.id : c.peerAccountId;
    final existing = byPeer[key];
    if (existing == null || _isNewer(c, existing)) byPeer[key] = c;
  }
  String sortKey(Conversation c) =>
      nameOf(c).toLowerCase().replaceFirst(RegExp('^@'), '');
  return byPeer.values.toList()
    ..sort((a, b) => sortKey(a).compareTo(sortKey(b)));
}

bool _isNewer(Conversation a, Conversation b) {
  final at = a.lastMessage?.serverTs;
  final bt = b.lastMessage?.serverTs;
  return at != null && (bt == null || at.isAfter(bt));
}
