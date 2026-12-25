import 'package:flutter/foundation.dart';

import '../../../core/secure_storage/secure_storage.dart';

/// Remembers, across restarts, that this device was just linked (or recovered
/// beside other devices) and may still be sent its chats.
///
/// Set once by the link/recovery flow, so relaunching the app resumes the same
/// wait instead of starting a new one. It ends at the deadline, when the first
/// conversation arrives, or when the user stops waiting.
class HistoryExpectationStore {
  HistoryExpectationStore(
    this._storage, {
    DateTime Function() now = DateTime.now,
    this.window = const Duration(minutes: 2),
  }) : _now = now;

  static const String storageKey = 'history.expected_until';

  final SecureStorage _storage;
  final DateTime Function() _now;
  final Duration window;

  int? _untilMs;

  /// True while history may still arrive. A deadline further away than
  /// [window] means the clock was set back, and counts as over.
  bool get pending {
    final until = _untilMs;
    if (until == null) return false;
    final left = until - _now().millisecondsSinceEpoch;
    return left > 0 && left <= window.inMilliseconds;
  }

  /// Starts the wait.
  Future<void> expect() async {
    final until = _now().add(window).millisecondsSinceEpoch;
    _untilMs = until;
    try {
      await _storage.putString(storageKey, '$until');
    } catch (e) {
      debugPrint('history expectation not saved: $e');
    }
  }

  /// Reads the saved deadline, dropping one that has passed.
  Future<void> load() async {
    try {
      final raw = await _storage.getString(storageKey);
      _untilMs = raw == null ? null : int.tryParse(raw);
      if (_untilMs != null && !pending) await end();
    } catch (e) {
      debugPrint('history expectation unreadable: $e');
    }
  }

  /// Stops the wait for good.
  Future<void> end() async {
    _untilMs = null;
    try {
      await _storage.delete(storageKey);
    } catch (e) {
      debugPrint('history expectation not cleared: $e');
    }
  }
}
