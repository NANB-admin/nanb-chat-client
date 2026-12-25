import 'models/call_signal.dart';

/// How the GroupCallController puts signals on the wire. Every signal is an
/// E2EE group control message (the conversation's MLS group), so the server only
/// ever relays ciphertext.
abstract class GroupCallTransport {
  /// The "ring": deliver [signal] (an invite) to EVERY member device of the
  /// group through the stored + push path so closed/locked devices ring.
  Future<void> sendInvite({
    required String conversationId,
    required CallSignal signal,
  });

  /// Tell every member device of the group (join / leave / cancel). [pushKind]
  /// lets a cancel wake a device so it can stop ringing.
  Future<void> broadcast({
    required String conversationId,
    required CallSignal signal,
    String? pushKind,
  });

  /// Send [signal] to ONE member device (offer / answer / ICE / hello).
  Future<void> sendToDevice({
    required String conversationId,
    required String toDeviceId,
    required CallSignal signal,
  });
}
