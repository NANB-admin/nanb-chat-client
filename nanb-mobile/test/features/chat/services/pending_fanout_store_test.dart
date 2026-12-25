import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/network/api_client.dart';
import 'package:nanb_chat/core/secure_storage/secure_storage.dart';
import 'package:nanb_chat/features/chat/services/pending_fanout_store.dart';

SubmitMessagePayload _payload(String device) => SubmitMessagePayload(
      conversationId: '1to1:a:b',
      envelopeType: 'mls_application',
      recipientAccountId: 'acc-a',
      recipientDeviceId: device,
      ciphertext: [1, 2, 3],
      ttlSeconds: 60,
    );

void main() {
  group('PendingFanoutStore', () {
    test('a held copy survives a restart with its ciphertext', () async {
      final storage = SecureStorageInMemory();
      await PendingFanoutStore(storage: storage).add(_payload('web'));

      final legs = await PendingFanoutStore(storage: storage).load();

      expect(legs.single.payload.ciphertext, [1, 2, 3]);
    });

    test('a removed copy is gone', () async {
      final store = PendingFanoutStore(storage: SecureStorageInMemory());
      final id = await store.add(_payload('web'));

      await store.remove(id);

      expect(await store.load(), isEmpty);
    });

    test('concurrent adds are all kept', () async {
      final store = PendingFanoutStore(storage: SecureStorageInMemory());

      await Future.wait([store.add(_payload('a')), store.add(_payload('b'))]);

      expect(await store.load(), hasLength(2));
    });

    test('drops the oldest beyond the cap', () async {
      final store =
          PendingFanoutStore(storage: SecureStorageInMemory(), maxEntries: 1);
      await store.add(_payload('a'));

      await store.add(_payload('b'));

      expect((await store.load()).single.payload.recipientDeviceId, 'b');
    });

    test('ignores copies older than the server keeps envelopes', () async {
      var now = DateTime.utc(2026);
      final store = PendingFanoutStore(
          storage: SecureStorageInMemory(), now: () => now);
      await store.add(_payload('a'));

      now = now.add(const Duration(days: 31));

      expect(await store.load(), isEmpty);
    });
  });
}
