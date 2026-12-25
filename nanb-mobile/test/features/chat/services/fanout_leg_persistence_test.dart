import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/models/api_error.dart';
import 'package:nanb_chat/core/network/api_client.dart';
import 'package:nanb_chat/core/network/ws_client.dart';
import 'package:nanb_chat/core/secure_storage/secure_storage.dart';
import 'package:nanb_chat/features/chat/services/fanout_leg_retry.dart';
import 'package:nanb_chat/features/chat/services/pending_fanout_store.dart';

SubmitMessagePayload _payload(String device, [int byte = 1]) =>
    SubmitMessagePayload(
      conversationId: '1to1:a:b',
      envelopeType: 'mls_application',
      recipientAccountId: 'acc-a',
      recipientDeviceId: device,
      ciphertext: [byte],
    );

const _offline = ApiError(code: 'network', message: 'offline');

FanoutLegRetry _retry(
  PendingFanoutStore store,
  Future<void> Function(SubmitMessagePayload) submit,
) =>
    FanoutLegRetry(
      submit: (p) async {
        await submit(p);
        return SubmitMessageResult(envelopeId: 'e', serverTs: DateTime(2026));
      },
      delays: const [Duration.zero],
      sleep: (_) async {},
      store: store,
    );

void main() {
  late PendingFanoutStore store;

  setUp(() => store = PendingFanoutStore(storage: SecureStorageInMemory()));

  test('a copy the backoff gave up on stays owed', () async {
    await _retry(store, (_) async => throw _offline).retry(_payload('web'));

    expect(await store.load(), hasLength(1));
  });

  test('a delivered copy is no longer owed', () async {
    await _retry(store, (_) async {}).retry(_payload('web'));

    expect(await store.load(), isEmpty);
  });

  test('drain sends a copy left over from an earlier run', () async {
    await store.add(_payload('web'));
    final sent = <String>[];

    await _retry(store, (p) async => sent.add(p.recipientDeviceId)).drain();

    expect(sent, ['web']);
  });

  test('drain drops a copy the server refuses for good', () async {
    await store.add(_payload('web'));

    await _retry(store,
            (_) async => throw const WsSendException('account_not_found', 'x'))
        .drain();

    expect(await store.load(), isEmpty);
  });

  test('drain holds a stuck device later copies back, to keep order', () async {
    await store.add(_payload('web', 1));
    await store.add(_payload('web', 2));
    final tried = <int>[];

    await _retry(store, (p) async {
      tried.add(p.ciphertext.single);
      throw _offline;
    }).drain();

    expect(tried, [1]);
  });

  test('a stuck device does not block another device', () async {
    await store.add(_payload('dead'));
    await store.add(_payload('web'));
    final sent = <String>[];

    await _retry(store, (p) async {
      if (p.recipientDeviceId == 'dead') throw _offline;
      sent.add(p.recipientDeviceId);
    }).drain();

    expect(sent, ['web']);
  });

  group('isRetryable over the socket', () {
    test('retries a rate limit', () {
      expect(
          FanoutLegRetry.isRetryable(
              const WsSendException('forbidden', 'rate limited')),
          isTrue);
    });

    test('retries a full mailbox', () {
      expect(
          FanoutLegRetry.isRetryable(
              const WsSendException('mailbox_full', 'x')),
          isTrue);
    });

    test('retries a server fault', () {
      expect(
          FanoutLegRetry.isRetryable(
              const WsSendException('internal', 'internal')),
          isTrue);
    });
  });

  test('a copy whose message was deleted is dropped unsent', () async {
    await store.add(_payload('web'));
    final sent = <SubmitMessagePayload>[];

    await FanoutLegRetry(
      submit: (p) async {
        sent.add(p);
        return SubmitMessageResult(envelopeId: 'e', serverTs: DateTime(2026));
      },
      store: store,
      refresh: (_) async => null,
    ).drain();

    expect([sent.length, (await store.load()).length], [0, 0]);
  });

  test('a retry sends the refreshed copy, not the old bytes', () async {
    final sent = <int>[];

    await FanoutLegRetry(
      submit: (p) async {
        sent.add(p.ciphertext.single);
        return SubmitMessageResult(envelopeId: 'e', serverTs: DateTime(2026));
      },
      delays: const [Duration.zero],
      sleep: (_) async {},
      refresh: (_) async => _payload('web', 9),
    ).retry(_payload('web'));

    expect(sent, [9]);
  });

  test('the message a copy belongs to is remembered', () async {
    await store.add(_payload('web'), clientMsgId: 'cid-1', envelopeId: 'e-1');

    final leg = (await store.load()).single;

    expect([leg.clientMsgId, leg.envelopeId], ['cid-1', 'e-1']);
  });
}
