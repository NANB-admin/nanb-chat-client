import 'dart:async';

/// Coalesces envelope acks into few frames.
///
/// The receive path acks one envelope at a time, and a catch-up handles dozens
/// in a burst. The server allows ~8 frames/s per socket (burst 16) and drops the
/// excess SILENTLY, so those envelopes came back on every launch's drain, and
/// the dropped frames ate the tokens the user's first sends needed.
///
/// Leading edge: an ack with nothing recently sent goes out at once (a lone
/// live message is acked immediately). Anything arriving within [window] after
/// a send waits and leaves together at the end of it, so a burst costs one
/// frame per [window], well under the server's rate.
class AckBatcher {
  AckBatcher({
    required this.send,
    this.window = const Duration(milliseconds: 150),
    this.maxBatch = 200,
  });

  /// Delivers one batch (socket frame, else HTTP). Must not throw.
  final Future<void> Function(List<String> envelopeIds) send;

  final Duration window;

  /// A batch this large goes out without waiting for the window to end.
  final int maxBatch;

  final List<String> _pending = [];
  Timer? _timer;

  void add(List<String> envelopeIds) {
    if (envelopeIds.isEmpty) return;
    _pending.addAll(envelopeIds);
    if (_timer == null || _pending.length >= maxBatch) _flush();
  }

  void _flush() {
    if (_pending.isEmpty) return;
    final ids = List<String>.of(_pending);
    _pending.clear();
    _timer?.cancel();
    _timer = Timer(window, _onWindowEnd);
    unawaited(send(ids));
  }

  void _onWindowEnd() {
    _timer = null;
    _flush();
  }

  /// Sends whatever is waiting now and stops the timer.
  void dispose() {
    _timer?.cancel();
    _timer = null;
    if (_pending.isEmpty) return;
    final ids = List<String>.of(_pending);
    _pending.clear();
    unawaited(send(ids));
  }
}
