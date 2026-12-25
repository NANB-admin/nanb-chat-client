import 'dart:async';

/// Checks the socket while a browser tab is open. A browser can't see the
/// server's pings, so a connection lost without a close frame (sleep, a network
/// path change) otherwise reads as connected indefinitely.
class WsLivenessMonitor {
  WsLivenessMonitor({
    required Future<void> Function() verify,
    this.interval = const Duration(seconds: 25),
  }) : _verify = verify;

  final Future<void> Function() _verify;
  final Duration interval;
  Timer? _timer;

  void start() {
    _timer ??= Timer.periodic(interval, (_) => unawaited(_verify()));
  }

  /// The tab came back into view: check now.
  void onVisible() {
    if (_timer != null) unawaited(_verify());
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
  }
}
