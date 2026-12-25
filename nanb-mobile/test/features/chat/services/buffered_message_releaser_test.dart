import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/crypto/models/buffered_mls_message.dart';
import 'package:nanb_chat/core/models/envelope.dart' as wire;
import 'package:nanb_chat/features/chat/services/buffered_message_releaser.dart';

final _commit = wire.Envelope(
  envelopeId: 'commit-env',
  version: '1',
  domain: 'nanb',
  envelopeType: wire.EnvelopeType.mlsHandshake,
  conversationId: '1to1:a:b',
  senderDeviceId: 'dev-adder',
  recipientAccountId: 'acc-me',
  recipientDeviceId: 'dev-me',
  ciphertext: const [9],
  serverTs: DateTime.utc(2026, 11, 7, 21, 4),
);

class _Rig {
  final appended = <(wire.Envelope, List<int>)>[];
  Object? failOnce;
  var _ids = 0;

  late final releaser = BufferedMessageReleaser(
    append: (env, pt) async {
      final f = failOnce;
      if (f != null) {
        failOnce = null;
        throw f;
      }
      appended.add((env, pt));
    },
    newEnvelopeId: () => 'local-${_ids++}',
  );
}

void main() {
  group('BufferedMessageReleaser', () {
    test('appends a released message', () async {
      final rig = _Rig();

      await rig.releaser.release(_commit, const [
        BufferedMlsMessage(plaintext: [1, 2], senderClientId: 'dev-peer'),
      ]);

      expect(rig.appended.single.$2, [1, 2]);
    });

    test('attributes it to its authenticated sender, not the committer',
        () async {
      final rig = _Rig();

      await rig.releaser.release(_commit, const [
        BufferedMlsMessage(plaintext: [1], senderClientId: 'dev-peer'),
      ]);

      expect(rig.appended.single.$1.senderDeviceId, 'dev-peer');
    });

    test('gives each message its own envelope id', () async {
      final rig = _Rig();

      await rig.releaser.release(_commit, const [
        BufferedMlsMessage(plaintext: [1], senderClientId: 'dev-peer'),
        BufferedMlsMessage(plaintext: [2], senderClientId: 'dev-peer'),
      ]);

      expect(rig.appended.map((a) => a.$1.envelopeId), ['local-0', 'local-1']);
    });

    test('keeps the conversation of the commit', () async {
      final rig = _Rig();

      await rig.releaser.release(_commit, const [
        BufferedMlsMessage(plaintext: [1], senderClientId: 'dev-peer'),
      ]);

      expect(rig.appended.single.$1.conversationId, '1to1:a:b');
    });

    test('skips a buffered handshake message (no plaintext)', () async {
      final rig = _Rig();

      await rig.releaser.release(_commit, const [
        BufferedMlsMessage(plaintext: null, senderClientId: 'dev-peer'),
      ]);

      expect(rig.appended, isEmpty);
    });

    test('skips a message with no authenticated sender', () async {
      final rig = _Rig();

      await rig.releaser.release(_commit, const [
        BufferedMlsMessage(plaintext: [1]),
      ]);

      expect(rig.appended, isEmpty);
    });

    test('one message that fails to render does not stop the rest', () async {
      final rig = _Rig()..failOnce = StateError('db');

      await rig.releaser.release(_commit, const [
        BufferedMlsMessage(plaintext: [1], senderClientId: 'dev-peer'),
        BufferedMlsMessage(plaintext: [2], senderClientId: 'dev-peer'),
      ]);

      expect(rig.appended.single.$2, [2]);
    });

    test('the default envelope id is a UUID, so acking it is harmless',
        () async {
      final ids = <String>[];
      final releaser = BufferedMessageReleaser(
          append: (env, _) async => ids.add(env.envelopeId));

      await releaser.release(_commit, const [
        BufferedMlsMessage(plaintext: [1], senderClientId: 'dev-peer'),
      ]);

      expect(
          ids.single,
          matches(RegExp(
              r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
    });
  });
}
