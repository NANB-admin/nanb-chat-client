import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'sealed_envelope.dart';

/// Opens every blob in [sealed] with the X25519 private key [privateKey].
///
/// A top-level function that touches only its arguments so it can run inside
/// `Isolate.run` without dragging a bridge (and its storage handle) across.
/// Derives the key pair once for the whole batch. An entry that fails to open
/// is null.
Future<List<Uint8List?>> openSealedBlobs(
    List<int> privateKey, List<Uint8List> sealed) async {
  final codec = SealedEnvelope();
  final keyPair = await X25519().newKeyPairFromSeed(privateKey);
  final out = <Uint8List?>[];
  for (final blob in sealed) {
    try {
      out.add(await codec.openWithKeyPair(
          recipientKeyPair: keyPair, sealed: blob));
    } catch (_) {
      out.add(null);
    }
  }
  return out;
}
