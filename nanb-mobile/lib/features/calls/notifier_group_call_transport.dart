import '../chat/conversations_notifier.dart';
import 'group_call_transport.dart';
import 'models/call_signal.dart';

/// [GroupCallTransport] backed by [ConversationsNotifier]: every signal is an
/// E2EE control message in the group's MLS conversation. Resolves the CURRENT
/// notifier per send (a transport change rebuilds it — see
/// `NotifierCallTransport`).
class NotifierGroupCallTransport implements GroupCallTransport {
  NotifierGroupCallTransport({
    required ConversationsNotifier Function() notifier,
  }) : _notifier = notifier;

  final ConversationsNotifier Function() _notifier;

  @override
  Future<void> sendInvite({
    required String conversationId,
    required CallSignal signal,
  }) =>
      // The ring rides a 'call' push so a closed/locked device rings.
      _notifier().sendCallSignal(conversationId, signal, pushKind: 'call');

  @override
  Future<void> broadcast({
    required String conversationId,
    required CallSignal signal,
    String? pushKind,
  }) =>
      _notifier().sendCallSignal(conversationId, signal, pushKind: pushKind);

  @override
  Future<void> sendToDevice({
    required String conversationId,
    required String toDeviceId,
    required CallSignal signal,
  }) =>
      _notifier()
          .sendCallSignal(conversationId, signal, toDeviceId: toDeviceId);
}
