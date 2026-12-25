import '../models/chat_list_filter.dart';
import '../models/conversation.dart';
import '../models/conversation_kind.dart';

/// Picks and orders the conversations the chat list shows: the current shelf
/// (archived or not), the filter chip and the search query, pinned first and
/// then newest first.
List<Conversation> visibleConversations(
  List<Conversation> conversations, {
  required bool archived,
  required ChatListFilter filter,
  required String query,
}) {
  final q = _normalise(query.trim());
  // Blocked conversations live only under Settings → Blocked.
  final visible = conversations.where((c) {
    if (c.blocked || c.archived != archived) return false;
    if (!_passes(c, filter)) return false;
    if (q.isEmpty) return true;
    final name = c.kind == ConversationKind.group
        ? (c.groupName ?? '')
        : c.peerUsername;
    return _normalise(name).contains(q);
  }).toList();
  visible.sort((a, b) {
    if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
    final at = a.lastMessage?.serverTs;
    final bt = b.lastMessage?.serverTs;
    if (at == null && bt == null) return 0;
    if (at == null) return 1;
    if (bt == null) return -1;
    return bt.compareTo(at);
  });
  return visible;
}

bool _passes(Conversation c, ChatListFilter filter) => switch (filter) {
      ChatListFilter.all => true,
      ChatListFilter.unread => c.unreadCount > 0,
      ChatListFilter.groups => c.kind == ConversationKind.group,
    };

/// Case-insensitive, ignoring a leading '@' so '@bob' and 'BOB' both match.
String _normalise(String value) =>
    value.toLowerCase().replaceFirst(RegExp('^@'), '');
