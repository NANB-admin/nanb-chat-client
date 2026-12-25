import 'connection_log.dart';

/// Content-free timeline of the cold-start phases, as milliseconds since the
/// Dart entrypoint ran, written to [ConnectionLog] (Settings → Network → copy
/// connection log). Release builds drop every `print`, so without this there is
/// no way to see WHERE the first seconds after opening the app go.
///
/// Each phase is recorded once per process, and only for the first minute: after
/// that the app has long since started and the marks would be noise.
class StartupTimeline {
  StartupTimeline._();

  static final Stopwatch _clock = Stopwatch();
  static final Set<String> _seen = <String>{};
  static const Duration _window = Duration(minutes: 1);

  /// Starts the clock. Call first thing in `main()`.
  static void begin() {
    if (_clock.isRunning) return;
    _clock.start();
    mark('main');
  }

  /// Records that [phase] was reached, once.
  static void mark(String phase) {
    if (!_clock.isRunning || _clock.elapsed > _window) return;
    if (!_seen.add(phase)) return;
    ConnectionLog.instance.add('startup +${_clock.elapsedMilliseconds}ms $phase');
  }
}
