import 'package:flutter/foundation.dart';

/// An application message CoreCrypto held back because it arrived before the
/// Commit that creates its epoch (the server doesn't fan out in order), and
/// released once that Commit was processed. It rides on the Commit's
/// `DecryptMlsResult.buffered`; its own envelope is only ever answered with a
/// "buffered" error, so this is the one place its plaintext ever appears.
@immutable
class BufferedMlsMessage {
  const BufferedMlsMessage({required this.plaintext, this.senderClientId});

  /// Null for a buffered handshake message (nothing to render).
  final List<int>? plaintext;

  /// The MLS-authenticated sender device id, when CoreCrypto surfaced it.
  final String? senderClientId;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BufferedMlsMessage &&
          listEquals(plaintext, other.plaintext) &&
          senderClientId == other.senderClientId;

  @override
  int get hashCode => Object.hash(
        plaintext == null ? 0 : Object.hashAll(plaintext!),
        senderClientId,
      );
}
