import '../models/chat_message.dart';
import 'notifier_service_host.dart';

/// Finds our copy of the message an inbound control names.
///
/// The server gives every recipient device its own envelope id, so the sender's
/// id usually matches nothing here. The client message id is the same on every
/// device. The envelope id is still tried first, for controls from older
/// versions and messages that have no client message id.
class ControlTargetResolver {
  const ControlTargetResolver(this._host);

  final NotifierServiceHost _host;

  /// The loaded or stored message in [conversationId] named by [envelopeId] or
  /// [clientMsgId] that [accepts] allows, or null.
  Future<ChatMessage?> find(
    String conversationId, {
    required String envelopeId,
    String? clientMsgId,
    bool Function(ChatMessage message)? accepts,
  }) async {
    bool allowed(ChatMessage m) => accepts?.call(m) ?? true;
    final loaded =
        _host.conversation(conversationId)?.messages ?? const <ChatMessage>[];
    for (final m in loaded) {
      if (m.envelopeId == envelopeId && allowed(m)) return m;
    }
    if (clientMsgId != null) {
      for (final m in loaded) {
        if (m.clientMsgId == clientMsgId && allowed(m)) return m;
      }
    }
    if (envelopeId.isNotEmpty) {
      final stored = await _host.db.getMessage(envelopeId);
      if (stored != null &&
          stored.conversationId == conversationId &&
          allowed(stored)) {
        return stored;
      }
    }
    if (clientMsgId == null) return null;
    final matches =
        await _host.db.messagesByClientId(conversationId, clientMsgId);
    for (final m in matches) {
      if (allowed(m)) return m;
    }
    return null;
  }
}
