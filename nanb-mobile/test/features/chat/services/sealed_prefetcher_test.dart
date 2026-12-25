import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/models/envelope.dart' as wire;
import 'package:nanb_chat/features/chat/services/sealed_prefetcher.dart';

wire.Envelope env(String id, List<int> ciphertext) => wire.Envelope(
      envelopeId: id,
      version: '1',
      domain: 'chat',
      envelopeType: wire.EnvelopeType.sealed,
      conversationId: '',
      senderDeviceId: '',
      recipientAccountId: 'acct',
      recipientDeviceId: 'dev',
      ciphertext: ciphertext,
      serverTs: DateTime.utc(2026),
    );

void main() {
  group('SealedPrefetcher', () {
    test('hands back the opened bytes for a primed envelope', () async {
      final p = SealedPrefetcher(
          openBatch: (blobs) async =>
              [for (final b in blobs) Uint8List.fromList([b.first + 1])]);
      p.prime([env('a', [1])]);

      expect(await p.take('a'), [2]);
    });

    test('returns null for an envelope that was never primed', () {
      final p = SealedPrefetcher(openBatch: (b) async => const []);

      expect(p.take('zzz'), isNull);
    });

    test('hands an entry over only once', () async {
      final p = SealedPrefetcher(
          openBatch: (blobs) async => [for (final _ in blobs) Uint8List(1)]);
      p.prime([env('a', [1])]);
      p.take('a');

      expect(p.take('a'), isNull);
    });

    test('keeps results aligned with their envelopes across chunks', () async {
      final p = SealedPrefetcher(
          chunkSize: 2,
          openBatch: (blobs) async =>
              [for (final b in blobs) Uint8List.fromList([b.first])]);
      p.prime([for (var i = 0; i < 5; i++) env('e$i', [i])]);

      expect(await p.take('e4'), [4]);
    });

    test('splits the page into chunks of the configured size', () async {
      final sizes = <int>[];
      final p = SealedPrefetcher(
          chunkSize: 2,
          openBatch: (blobs) async {
            sizes.add(blobs.length);
            return [for (final _ in blobs) Uint8List(1)];
          });
      p.prime([for (var i = 0; i < 5; i++) env('e$i', [i])]);
      await p.take('e4');

      expect(sizes, [2, 2, 1]);
    });

    test('never runs two chunks at the same time', () async {
      var running = 0;
      var peak = 0;
      final p = SealedPrefetcher(
          chunkSize: 1,
          openBatch: (blobs) async {
            running++;
            if (running > peak) peak = running;
            await Future<void>.delayed(const Duration(milliseconds: 5));
            running--;
            return [for (final _ in blobs) Uint8List(1)];
          });
      p.prime([for (var i = 0; i < 4; i++) env('e$i', [i])]);
      await p.take('e3');

      expect(peak, 1);
    });

    test('resolves to null when the batch open throws', () async {
      final p =
          SealedPrefetcher(openBatch: (b) async => throw StateError('x'));
      p.prime([env('a', [1])]);

      expect(await p.take('a'), isNull);
    });

    test('passes through a null for an entry that could not be opened',
        () async {
      final p = SealedPrefetcher(openBatch: (b) async => [null]);
      p.prime([env('a', [1])]);

      expect(await p.take('a'), isNull);
    });

    test('resolves to null when the batch returns the wrong count', () async {
      final p = SealedPrefetcher(openBatch: (b) async => const []);
      p.prime([env('a', [1])]);

      expect(await p.take('a'), isNull);
    });

    test('clear forgets entries that were not taken', () async {
      final p = SealedPrefetcher(
          openBatch: (blobs) async => [for (final _ in blobs) Uint8List(1)]);
      p.prime([env('a', [1])]);

      p.clear();

      expect(p.take('a'), isNull);
    });
  });
}
