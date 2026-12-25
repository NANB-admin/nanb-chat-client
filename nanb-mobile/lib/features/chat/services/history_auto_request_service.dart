import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Makes a device that is missing history ask for it, without anyone pressing
/// anything.
///
/// The hand-off the phone does when a device is added is a one-shot send: if
/// it is lost (phone closed, device not in the group yet) nothing retries it.
/// So the device that is missing history asks for it itself, a few times:
///
/// - not until [initialDelay] after the first run, so the phone's own hand-off
///   gets the chance to deliver the history first and this only fills gaps;
/// - for every chat, up to [maxAttempts] requests, at least [retryAfter]
///   apart, so a lost request or reply is retried;
/// - only inside [window] from the first run, so a long-settled device stops
///   asking;
/// - a request that could not be sent (this device is not in that chat's group
///   yet) does not use up an attempt, so it is retried once the device joins.
///
/// Asking twice is harmless: the replying device rate-limits and the receiver
/// ignores messages it already has.
class HistoryAutoRequestService {
  HistoryAutoRequestService({
    required Iterable<String> Function() conversationIds,
    required Future<bool> Function(String conversationId) requestConversation,
    required Future<String?> Function() load,
    required Future<void> Function(String json) save,
    this.initialDelay = const Duration(minutes: 2),
    this.maxAttempts = 3,
    this.retryAfter = const Duration(minutes: 10),
    this.window = const Duration(days: 3),
    DateTime Function() now = DateTime.now,
  })  : _conversationIds = conversationIds,
        _request = requestConversation,
        _load = load,
        _save = save,
        _now = now;

  final Iterable<String> Function() _conversationIds;
  final Future<bool> Function(String) _request;
  final Future<String?> Function() _load;
  final Future<void> Function(String) _save;
  final DateTime Function() _now;
  final Duration initialDelay;
  final int maxAttempts;
  final Duration retryAfter;
  final Duration window;

  int? _startedMs;
  final Map<String, ({int attempts, int lastMs})> _state = {};
  bool _loaded = false;
  bool _running = false;

  /// Forgets all attempts, for a new account or a new link on this device.
  void reset() {
    _startedMs = null;
    _state.clear();
    _loaded = false;
  }

  /// Sends whatever requests are due. Cheap when nothing is: the state is kept
  /// in memory after the first call. Returns how many requests were sent.
  Future<int> tick() async {
    if (_running) return 0;
    _running = true;
    try {
      await _ensureLoaded();
      final nowMs = _now().millisecondsSinceEpoch;
      var dirty = false;
      if (_startedMs == null) {
        _startedMs = nowMs;
        dirty = true;
      }
      if (nowMs - _startedMs! > window.inMilliseconds) {
        if (dirty) await _persist();
        return 0;
      }
      if (nowMs - _startedMs! < initialDelay.inMilliseconds) {
        if (dirty) await _persist();
        return 0;
      }
      var sent = 0;
      for (final id in _conversationIds().toList()) {
        final entry = _state[id];
        if (entry != null && entry.attempts >= maxAttempts) continue;
        if (entry != null && nowMs - entry.lastMs < retryAfter.inMilliseconds) {
          continue;
        }
        if (!await _request(id)) continue;
        _state[id] = (attempts: (entry?.attempts ?? 0) + 1, lastMs: nowMs);
        sent++;
        dirty = true;
      }
      if (dirty) await _persist();
      return sent;
    } finally {
      _running = false;
    }
  }

  Future<void> _ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final raw = await _load();
      if (raw == null) return;
      final json = jsonDecode(raw) as Map<String, dynamic>;
      _startedMs = json['startedMs'] as int?;
      final convos = (json['convos'] as Map<String, dynamic>?) ?? const {};
      convos.forEach((id, v) {
        final m = v as Map<String, dynamic>;
        _state[id] = (attempts: m['n'] as int, lastMs: m['t'] as int);
      });
    } catch (e) {
      debugPrint('history auto-request state unreadable, starting over: $e');
    }
  }

  Future<void> _persist() async {
    try {
      await _save(jsonEncode({
        'startedMs': _startedMs,
        'convos': {
          for (final e in _state.entries)
            e.key: {'n': e.value.attempts, 't': e.value.lastMs},
        },
      }));
    } catch (_) {/* best-effort; worst case it asks once more */}
  }
}
