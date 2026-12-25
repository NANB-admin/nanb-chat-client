import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/models/receive_phase.dart';
import 'package:nanb_chat/features/chat/services/receive_phase_clock.dart';

void main() {
  group('ReceivePhaseClock', () {
    test('returns the measured body result', () async {
      final clock = ReceivePhaseClock();

      final v = await clock.measure(ReceivePhase.decrypt, () async => 7);

      expect(v, 7);
    });

    test('accumulates elapsed time under the measured phase', () async {
      final clock = ReceivePhaseClock();

      await clock.measure(ReceivePhase.persist,
          () => Future<void>.delayed(const Duration(milliseconds: 20)));

      expect(clock.total(ReceivePhase.persist),
          greaterThanOrEqualTo(const Duration(milliseconds: 15)));
    });

    test('keeps phases separate', () async {
      final clock = ReceivePhaseClock();

      await clock.measure(ReceivePhase.persist,
          () => Future<void>.delayed(const Duration(milliseconds: 20)));

      expect(clock.total(ReceivePhase.unseal), Duration.zero);
    });

    test('still records time when the body throws', () async {
      final clock = ReceivePhaseClock();

      await clock.measure<void>(ReceivePhase.decrypt, () async {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        throw StateError('boom');
      }).catchError((_) {});

      expect(clock.total(ReceivePhase.decrypt),
          greaterThanOrEqualTo(const Duration(milliseconds: 15)));
    });

    test('rethrows the body error', () async {
      final clock = ReceivePhaseClock();

      await expectLater(
          clock.measure<void>(
              ReceivePhase.decrypt, () async => throw StateError('x')),
          throwsStateError);
    });

    test('reset clears the totals', () async {
      final clock = ReceivePhaseClock();
      await clock.measure(ReceivePhase.persist,
          () => Future<void>.delayed(const Duration(milliseconds: 5)));

      clock.reset();

      expect(clock.total(ReceivePhase.persist), Duration.zero);
    });
  });
}
