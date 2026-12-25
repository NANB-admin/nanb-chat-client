import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/crypto/media_cipher.dart';
import 'package:nanb_chat/core/crypto/off_ui_thread.dart';

void main() {
  group('runOffUiThread', () {
    test('runs the task inline in the browser (which has no isolates)', () async {
      final result = await runOffUiThread(() async => 42, isWeb: true);

      expect(result, 42);
    });

    test('runs the task on a background isolate on a phone', () async {
      final result = await runOffUiThread(() async => 42, isWeb: false);

      expect(result, 42);
    });

    test('an error inside the task still reaches the caller', () async {
      await expectLater(
        runOffUiThread<int>(() async => throw StateError('boom'), isWeb: true),
        throwsStateError,
      );
    });
  });

  group('MediaCipher', () {
    test('round-trips bytes through encrypt and decrypt', () async {
      final plain = List<int>.generate(1000, (i) => i % 256);

      final enc = await MediaCipher.encrypt(plain);
      final dec = await MediaCipher.decrypt(ciphertext: enc.ciphertext, key: enc.key);

      expect(dec, plain);
    });
  });
}
