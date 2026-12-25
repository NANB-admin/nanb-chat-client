import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/crypto/sealed_blob_batch.dart';
import 'package:nanb_chat/core/crypto/sealed_envelope.dart';

void main() {
  final codec = SealedEnvelope();

  Future<(List<int> pub, List<int> priv)> newKeys() async {
    final kp = await X25519().newKeyPair();
    return (
      (await kp.extractPublicKey()).bytes,
      await kp.extractPrivateKeyBytes(),
    );
  }

  group('openSealedBlobs', () {
    test('opens each blob in order', () async {
      final (pub, priv) = await newKeys();
      final blobs = [
        await codec.seal(recipientX25519PubKey: pub, plaintext: const [1]),
        await codec.seal(recipientX25519PubKey: pub, plaintext: const [2]),
      ];

      final out = await openSealedBlobs(priv, blobs);

      expect(out, [
        const [1],
        const [2]
      ]);
    });

    test('yields null for a blob sealed to someone else', () async {
      final (pub, _) = await newKeys();
      final (_, otherPriv) = await newKeys();
      final blob =
          await codec.seal(recipientX25519PubKey: pub, plaintext: const [1]);

      final out = await openSealedBlobs(otherPriv, [blob]);

      expect(out, [null]);
    });

    test('a bad blob does not stop the ones after it', () async {
      final (pub, priv) = await newKeys();
      final good =
          await codec.seal(recipientX25519PubKey: pub, plaintext: const [9]);

      final out = await openSealedBlobs(priv, [Uint8List(3), good]);

      expect(out.last, const [9]);
    });
  });

  group('SealedEnvelope.openWithKeyPair', () {
    test('opens what open() opens', () async {
      final (pub, priv) = await newKeys();
      final blob =
          await codec.seal(recipientX25519PubKey: pub, plaintext: const [4, 5]);
      final kp = await X25519().newKeyPairFromSeed(priv);

      expect(await codec.openWithKeyPair(recipientKeyPair: kp, sealed: blob),
          const [4, 5]);
    });
  });
}
