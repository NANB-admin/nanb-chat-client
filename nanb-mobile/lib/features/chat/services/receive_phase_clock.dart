import '../models/receive_phase.dart';

/// Accumulates wall-clock time per [ReceivePhase], content-free.
///
/// One instance is shared by the notifier and the receivers; catch-up resets it
/// at the start of a drain and reads the totals at the end. Catch-up processes
/// envelopes one at a time, so the phases do not overlap within a drain.
class ReceivePhaseClock {
  final Map<ReceivePhase, int> _micros = {};

  /// Runs [body], adding its elapsed time to [phase] even when it throws.
  Future<T> measure<T>(ReceivePhase phase, Future<T> Function() body) async {
    final clock = Stopwatch()..start();
    try {
      return await body();
    } finally {
      _micros[phase] = (_micros[phase] ?? 0) + clock.elapsedMicroseconds;
    }
  }

  /// Time accumulated in [phase] since the last [reset].
  Duration total(ReceivePhase phase) =>
      Duration(microseconds: _micros[phase] ?? 0);

  void reset() => _micros.clear();
}
