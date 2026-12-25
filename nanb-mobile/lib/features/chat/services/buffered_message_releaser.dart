import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../../core/crypto/models/buffered_mls_message.dart';
import '../../../core/models/envelope.dart' as wire;

/// Renders the application messages CoreCrypto held back until a Commit
/// arrived (see [BufferedMlsMessage]).
///
/// Each one arrived on its own envelope BEFORE the Commit that creates its
/// epoch; that envelope was answered "buffered" and acked, so this is the only
/// chance to show it. Without this the message existed on the sender and on
/// every device that happened to receive things in order, and nowhere else.
class BufferedMessageReleaser {
  BufferedMessageReleaser({
    required Future<void> Function(wire.Envelope env, List<int> plaintext)
        append,
    String Function()? newEnvelopeId,
  })  : _append = append,
        _newEnvelopeId = newEnvelopeId ?? _randomV4Uuid;

  final Future<void> Function(wire.Envelope env, List<int> plaintext) _append;
  final String Function() _newEnvelopeId;

  /// Appends every buffered message with a plaintext, attributed to its
  /// MLS-authenticated sender. A message whose sender CoreCrypto didn't surface
  /// is skipped: nothing would authenticate who wrote it. Each gets a fresh
  /// local envelope id (its real one isn't known here); duplicates are still
  /// caught by the `_cid` the body carries. One failure doesn't stop the rest.
  Future<void> release(
      wire.Envelope commitEnv, List<BufferedMlsMessage> buffered) async {
    for (final b in buffered) {
      final plaintext = b.plaintext;
      final sender = b.senderClientId;
      if (plaintext == null || sender == null || sender.isEmpty) continue;
      final env = wire.Envelope(
        envelopeId: _newEnvelopeId(),
        version: commitEnv.version,
        domain: commitEnv.domain,
        envelopeType: wire.EnvelopeType.mlsApplication,
        conversationId: commitEnv.conversationId,
        senderDeviceId: sender,
        recipientAccountId: commitEnv.recipientAccountId,
        recipientDeviceId: commitEnv.recipientDeviceId,
        ciphertext: const [],
        serverTs: commitEnv.serverTs,
      );
      try {
        await _append(env, plaintext);
      } catch (e) {
        debugPrint('buffered message on ${commitEnv.conversationId} '
            'not rendered: $e');
      }
    }
  }

  /// A UUID, so acking the synthetic id is a harmless no-op on the server.
  static String _randomV4Uuid() {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    bytes[6] = (bytes[6] & 0x0F) | 0x40;
    bytes[8] = (bytes[8] & 0x3F) | 0x80;
    final hs = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hs.substring(0, 8)}-${hs.substring(8, 12)}-'
        '${hs.substring(12, 16)}-${hs.substring(16, 20)}-'
        '${hs.substring(20)}';
  }
}
