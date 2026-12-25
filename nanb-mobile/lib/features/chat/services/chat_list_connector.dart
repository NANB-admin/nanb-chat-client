import 'dart:async';

import 'package:flutter/foundation.dart';

/// Connects the chat list and keeps trying until the chats are loaded, so a
/// failed start never leaves the screen on a spinner.
class ChatListConnector extends ChangeNotifier {
  ChatListConnector({
    required Future<void> Function() connect,
    required bool Function() loaded,
    required Future<void> Function() onConnected,
    this.retryWaits = const [
      Duration(seconds: 2),
      Duration(seconds: 5),
      Duration(seconds: 15),
      Duration(seconds: 30),
    ],
  })  : _connect = connect,
        _loaded = loaded,
        _onConnected = onConnected;

  final Future<void> Function() _connect;
  final bool Function() _loaded;
  final Future<void> Function() _onConnected;
  final List<Duration> retryWaits;

  Timer? _timer;
  int _failures = 0;
  bool _running = false;
  bool _failed = false;
  bool _disposed = false;

  /// True after an attempt that left the chats unloaded.
  bool get failed => _failed;

  Future<void> start() => _attempt();

  /// Tries again now instead of waiting for the next scheduled attempt.
  Future<void> retry() => _attempt();

  Future<void> _attempt() async {
    if (_running || _disposed) return;
    _running = true;
    _timer?.cancel();
    var connected = false;
    try {
      await _connect();
      connected = _loaded();
    } catch (e) {
      debugPrint('chat list connect failed: $e');
      // A failure after the chats loaded is not a stuck screen.
      connected = _isLoaded();
    }
    _running = false;
    if (_disposed) return;
    _setFailed(!connected);
    if (!connected) {
      final wait = retryWaits[_failures.clamp(0, retryWaits.length - 1)];
      _failures++;
      _timer = Timer(wait, () => unawaited(_attempt()));
      return;
    }
    _failures = 0;
    try {
      await _onConnected();
    } catch (e) {
      // A provider rebuild can dispose the notifier mid-way; the replacement
      // gets its own connector.
      debugPrint('chat list follow-up failed: $e');
    }
  }

  bool _isLoaded() {
    try {
      return _loaded();
    } catch (_) {
      return false;
    }
  }

  void _setFailed(bool value) {
    if (_failed == value) return;
    _failed = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
