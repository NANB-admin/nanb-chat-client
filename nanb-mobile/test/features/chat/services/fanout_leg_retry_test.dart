import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/models/api_error.dart';
import 'package:nanb_chat/core/network/api_client.dart';
import 'package:nanb_chat/core/network/ws_client.dart';
import 'package:nanb_chat/features/chat/services/fanout_leg_retry.dart';

final _payload = SubmitMessagePayload(
  conversationId: '1to1:a:b',
  envelopeType: 'mls_application',
  recipientAccountId: 'acc-b',
  recipientDeviceId: 'dev-b2',
  ciphertext: [1, 2, 3],
);

class _Submitter {
  _Submitter(this.failures);

  /// Errors thrown by successive attempts; once exhausted, attempts succeed.
  final List<Object> failures;
  final attempts = <SubmitMessagePayload>[];

  Future<SubmitMessageResult> call(SubmitMessagePayload p) async {
    attempts.add(p);
    if (attempts.length <= failures.length) throw failures[attempts.length - 1];
    return SubmitMessageResult(envelopeId: 'e', serverTs: DateTime.utc(2026));
  }
}

FanoutLegRetry _retry(_Submitter s) => FanoutLegRetry(
      submit: s.call,
      delays: const [Duration.zero, Duration.zero, Duration.zero],
      sleep: (_) async {},
    );

void main() {
  group('FanoutLegRetry.retry', () {
    test('delivers once a later attempt is accepted', () async {
      final s = _Submitter([TimeoutException('slow')]);

      expect(await _retry(s).retry(_payload), isTrue);
    });

    test('re-submits the same payload, so nothing is re-encrypted', () async {
      final s = _Submitter([const WsDisconnectedException()]);

      await _retry(s).retry(_payload);

      expect(s.attempts.every((p) => identical(p, _payload)), isTrue);
    });

    test('stops at a 4xx, which the server refused on its merits', () async {
      final s = _Submitter([
        const ApiError(code: 'account_not_found', message: 'gone', statusCode: 404),
      ]);

      expect(await _retry(s).retry(_payload), isFalse);
      expect(s.attempts, hasLength(1));
    });

    test('gives up after its last delay', () async {
      final s = _Submitter([
        for (var i = 0; i < 5; i++) TimeoutException('slow'),
      ]);

      expect(await _retry(s).retry(_payload), isFalse);
      expect(s.attempts, hasLength(3));
    });

    test('waits before each attempt', () async {
      final waits = <Duration>[];
      final s = _Submitter([]);
      final retry = FanoutLegRetry(
        submit: s.call,
        delays: const [Duration(seconds: 7)],
        sleep: (d) async => waits.add(d),
      );

      await retry.retry(_payload);

      expect(waits, [const Duration(seconds: 7)]);
    });
  });

  group('FanoutLegRetry.isRetryable', () {
    test('a send_error frame is final', () {
      expect(FanoutLegRetry.isRetryable(const WsSendException('x', 'y')), isFalse);
    });

    test('a 5xx is worth another try', () {
      expect(
          FanoutLegRetry.isRetryable(
              const ApiError(code: 'internal', message: 'x', statusCode: 503)),
          isTrue);
    });

    test('a request that never reached the server is worth another try', () {
      expect(
          FanoutLegRetry.isRetryable(
              const ApiError(code: 'network', message: 'x')),
          isTrue);
    });

    test('a lost socket is worth another try', () {
      expect(FanoutLegRetry.isRetryable(const WsDisconnectedException()), isTrue);
    });
  });
}
