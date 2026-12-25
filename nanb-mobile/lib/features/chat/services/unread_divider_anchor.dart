import '../models/conversation.dart';
import '../models/message_kind.dart';

/// Finds the first message that was unread when a chat was opened, and keeps
/// answering with it after the chat is marked read. One per open thread.
class UnreadDividerAnchor {
  int? _unreadAtOpen;
  String? _envelopeId;
  bool _settled = false;

  /// The envelope id the "New messages" divider goes before, or null for none.
  /// The unread count is taken from the first conversation passed in.
  String? resolve(Conversation conversation) {
    final unread = _unreadAtOpen ??= conversation.unreadCount;
    if (_settled || unread == 0) return _envelopeId;
    final incoming = conversation.messages
        .where((m) => !m.mine && m.kind != MessageKind.system)
        .toList();
    // Not loaded yet: try again on the next call.
    if (incoming.isEmpty) return null;
    _settled = true;
    final index = incoming.length > unread ? incoming.length - unread : 0;
    return _envelopeId = incoming[index].envelopeId;
  }
}
