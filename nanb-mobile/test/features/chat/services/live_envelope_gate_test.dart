import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/models/envelope.dart';
import 'package:nanb_chat/features/chat/services/live_envelope_gate.dart';

Envelope _env(String id,
        {int second = 0,
        String type = EnvelopeType.mlsApplication,
        String conversation = 'c'}) =>
    Envelope(
      envelopeId: id,
      version: 'v1',
      domain: 'nanb.link',
      envelopeType: type,
      conversationId: conversation,
      senderDeviceId: 's',
      recipientAccountId: 'a',
      recipientDeviceId: 'd',
      ciphertext: const [],
      serverTs: DateTime.utc(2026, 1, 1, 0, 0, second),
    );

void main() {
  late List<String> processed;
  late LiveEnvelopeGate gate;

  setUp(() {
    processed = [];
    gate = LiveEnvelopeGate((env) async => processed.add(env.envelopeId));
  });

  test('passes envelopes through when open', () {
    gate.add(_env('a'));

    expect(processed, ['a']);
  });

  test('processes one at a time, in the order they arrived', () async {
    final first = Completer<void>();
    gate = LiveEnvelopeGate((env) async {
      processed.add(env.envelopeId);
      if (env.envelopeId == 'a') await first.future;
    });

    gate.add(_env('a'));
    gate.add(_env('b'));
    await pumpEventQueue();

    expect(processed, ['a']);
    first.complete();
  });

  test('holds them during a drain', () {
    gate.hold();

    gate.add(_env('a'));

    expect(processed, isEmpty);
  });

  test('releases them oldest first', () async {
    gate.hold();
    gate.add(_env('late', second: 2));
    gate.add(_env('early', second: 1));

    await gate.release();

    expect(processed, ['early', 'late']);
  });

  test('does not repeat one the drain consumed', () async {
    gate.hold();
    gate.add(_env('a'));
    gate.forget(['a']);

    await gate.release();

    expect(processed, isEmpty);
  });

  test('a typing signal is not held', () {
    gate.hold();

    gate.add(_env('t', type: EnvelopeType.typing));

    expect(processed, ['t']);
  });

  test('is open again after release', () async {
    gate.hold();
    await gate.release();

    gate.add(_env('a'));

    expect(processed, ['a']);
  });

  group('after a handler hangs', () {
    late Completer<void> stuck;

    Future<void> hang(String conversation) async {
      stuck = Completer<void>();
      gate = LiveEnvelopeGate((env) async {
        // A sealed envelope only shows its chat once opened.
        if (!gate.admit(env.envelopeId,
            env.envelopeId.startsWith('other') ? 'd' : 'c')) {
          return;
        }
        processed.add(env.envelopeId);
        if (env.envelopeId == 'a') await stuck.future;
      }, timeout: const Duration(milliseconds: 10));
      gate.add(_env('a', conversation: conversation));
      await Future<void>.delayed(const Duration(milliseconds: 30));
    }

    test('its chat does not hold up the others', () async {
      await hang('c');

      gate.add(_env('b'));
      gate.add(_env('other', conversation: 'd'));
      await pumpEventQueue();

      expect(processed, ['a', 'other']);
    });

    test('the same holds for sealed envelopes', () async {
      await hang('');

      gate.add(_env('b', conversation: ''));
      gate.add(_env('other', conversation: ''));
      await pumpEventQueue();

      expect(processed, ['a', 'other']);
    });

    test('the skipped ones go through once it finishes', () async {
      await hang('c');
      gate.add(_env('b'));

      stuck.complete();
      await pumpEventQueue();

      expect(processed, ['a', 'b']);
    });
  });
}
