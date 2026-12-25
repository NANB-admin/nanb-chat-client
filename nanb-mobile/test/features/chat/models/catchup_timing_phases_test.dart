import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/models/catchup_timing.dart';

CatchupTiming timing({
  Duration unseal = Duration.zero,
  Duration decrypt = Duration.zero,
  Duration persist = Duration.zero,
}) =>
    CatchupTiming(
      envelopes: 10,
      pages: 1,
      fetch: const Duration(milliseconds: 100),
      process: const Duration(milliseconds: 1000),
      total: const Duration(milliseconds: 1100),
      slowest: Duration.zero,
      slowestType: '',
      unseal: unseal,
      decrypt: decrypt,
      persist: persist,
    );

void main() {
  group('CatchupTiming phases', () {
    test('omits the phase breakdown when nothing was attributed', () {
      expect(timing().summary, isNot(contains('per msg')));
    });

    test('reports the mean unseal time per message', () {
      final t = timing(unseal: const Duration(milliseconds: 300));

      expect(t.summary, contains('unseal 30ms'));
    });

    test('reports the mean decrypt time per message', () {
      final t = timing(decrypt: const Duration(milliseconds: 200));

      expect(t.summary, contains('decrypt 20ms'));
    });

    test('reports the mean persist time per message', () {
      final t = timing(persist: const Duration(milliseconds: 100));

      expect(t.summary, contains('persist 10ms'));
    });

    test('reports the unattributed remainder as other', () {
      final t = timing(
        unseal: const Duration(milliseconds: 300),
        decrypt: const Duration(milliseconds: 200),
        persist: const Duration(milliseconds: 100),
      );

      expect(t.summary, contains('other 40ms'));
    });
  });
}
