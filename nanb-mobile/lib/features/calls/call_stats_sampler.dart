import 'dart:async';

import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'call_stats_parser.dart';
import 'models/call_quality_sample.dart';

/// Periodically samples a live peer connection's stats and hands each
/// [CallQualitySample] to [onSample] (production: the content-free
/// `ConnectionLog`, readable from Settings → Network). First sample [firstDelay]
/// after [start], then every [interval]. Never throws and never touches the
/// call: every failure is swallowed, and a slow `getStats` can't pile up.
class CallStatsSampler {
  CallStatsSampler({
    required Future<List<StatsReport>> Function() fetch,
    required void Function(CallQualitySample sample) onSample,
    this.firstDelay = const Duration(seconds: 5),
    this.interval = const Duration(seconds: 10),
  })  : _fetch = fetch,
        _onSample = onSample;

  final Future<List<StatsReport>> Function() _fetch;
  final void Function(CallQualitySample sample) _onSample;
  final Duration firstDelay;
  final Duration interval;

  Timer? _timer;
  bool _stopped = true;
  bool _inFlight = false;
  CallQualitySample? _previous;

  /// Begins sampling; a second call while running is a no-op.
  void start() {
    if (!_stopped) return;
    _stopped = false;
    _timer = Timer(firstDelay, _tick);
  }

  /// Stops sampling for good (until [start] again).
  void stop() {
    _stopped = true;
    _timer?.cancel();
    _timer = null;
    _previous = null;
  }

  Future<void> _tick() async {
    if (_stopped) return;
    if (!_inFlight) {
      _inFlight = true;
      try {
        final raw = parseCallStats(await _fetch());
        final sample = raw.withRecentFrom(_previous);
        _previous = raw;
        if (!_stopped) _onSample(sample);
      } catch (_) {/* diagnostics must never affect the call */}
      _inFlight = false;
    }
    if (!_stopped) _timer = Timer(interval, _tick);
  }
}
