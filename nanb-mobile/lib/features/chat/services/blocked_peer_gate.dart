import '../models/conversation_kind.dart';
import '../models/message_control.dart';
import 'notifier_service_host.dart';

/// What a blocked 1:1 contact may no longer put into the chat. It is still
/// decrypted, so the keys stay in step for an unblock, and then dropped.
class BlockedPeerGate {
  const BlockedPeerGate(this._host);

  final NotifierServiceHost _host;

  /// True for something sent by the other side of a blocked 1:1. Our own
  /// devices' copies and self-sync are never held back.
  Future<bool> holdsBack({
    required String conversationId,
    required String senderDeviceId,
    required String myDeviceId,
  }) async {
    final convo = _host.conversation(conversationId);
    if (convo == null ||
        !convo.blocked ||
        convo.kind != ConversationKind.oneToOne) {
      return false;
    }
    return !await _host.isMyDeviceWarm(senderDeviceId, myDeviceId);
  }

  /// Controls that add to what is on screen. The rest (unsend, receipts,
  /// account deletion, keys) still applies.
  static bool addsContent(MessageControl control) =>
      control.isReaction ||
      control.isEdit ||
      control.isLinkPreview ||
      control.isPin ||
      control.isScreenshot;
}
