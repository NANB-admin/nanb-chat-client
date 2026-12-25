import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/models/envelope.dart' as wire;

/// Puts live envelopes through one at a time, oldest first, and holds them back
/// while the socket is down or a backlog is being drained.
///
/// MLS only opens a sender's messages roughly in order (CoreCrypto tolerates
/// about one step back): a new one decrypted ahead of queued ones loses them for
/// good. Signals that carry no ciphertext go straight through.
class LiveEnvelopeGate {
  LiveEnvelopeGate(
    this._process, {
    Duration timeout = const Duration(seconds: 90),
  }) : _timeout = timeout;

  final Future<void> Function(wire.Envelope) _process;

  /// A handler that hangs must not keep everything behind it waiting.
  final Duration _timeout;

  final List<wire.Envelope> _queue = [];
  bool _holding = false;
  Future<void>? _pumping;
  int _holds = 0;

  /// Chats whose handler hung and still holds their lock, with the envelopes
  /// waiting for it. Anything queued behind that lock would stall every chat.
  final Map<String, List<wire.Envelope>> _wedged = {};
  wire.Envelope? _current;
  String _currentConversation = '';

  /// Counts [hold] calls, so a drain can tell whether the socket dropped while
  /// it ran.
  int get holds => _holds;

  void add(wire.Envelope env) {
    if (_carriesNoCiphertext(env.envelopeType)) {
      unawaited(_process(env));
      return;
    }
    _queue.add(env);
    _pump();
  }

  /// Called by the handler once it knows which chat an envelope is for (a
  /// sealed one doesn't say from outside). False when that chat is wedged: the
  /// envelope is set aside and the handler must leave it alone.
  bool admit(String envelopeId, String conversationId) {
    final current = _current;
    if (current == null || current.envelopeId != envelopeId) return true;
    _currentConversation = conversationId;
    final waiting = _wedged[conversationId];
    if (waiting == null) return true;
    waiting.add(current);
    return false;
  }

  void hold() {
    _holding = true;
    _holds++;
  }

  /// Drops queued envelopes the drain has consumed meanwhile.
  void forget(Iterable<String> envelopeIds) {
    if (_queue.isEmpty) return;
    final ids = envelopeIds.toSet();
    _queue.removeWhere((env) => ids.contains(env.envelopeId));
  }

  /// Processes what was held, then lets envelopes through again.
  Future<void> release() {
    _holding = false;
    return _pump();
  }

  /// Forgets everything queued (disconnect): the server still has it all.
  void clear() {
    _queue.clear();
    for (final waiting in _wedged.values) {
      waiting.clear();
    }
    _holding = false;
  }

  Future<void> _pump() {
    final running = _pumping;
    if (running != null) return running;
    if (_holding || _queue.isEmpty) return Future<void>.value();
    final done = Completer<void>();
    _pumping = done.future;
    unawaited(_drainQueue().whenComplete(() {
      _pumping = null;
      done.complete();
      _pump();
    }));
    return done.future;
  }

  Future<void> _drainQueue() async {
    while (!_holding && _queue.isNotEmpty) {
      var oldest = 0;
      for (var i = 1; i < _queue.length; i++) {
        if (_queue[i].serverTs.isBefore(_queue[oldest].serverTs)) oldest = i;
      }
      final env = _queue.removeAt(oldest);
      final waiting = _wedged[env.conversationId];
      if (waiting != null) {
        waiting.add(env);
        continue;
      }
      _current = env;
      _currentConversation = env.conversationId;
      Future<void>? handling;
      try {
        handling = _process(env);
        await handling.timeout(_timeout);
      } on TimeoutException {
        debugPrint('envelope ${env.envelopeId} hung; setting its chat aside');
        _wedge(_currentConversation, handling);
      } catch (e) {
        // Unacked, so it comes back on the next catch-up.
        debugPrint('envelope ${env.envelopeId} failed: $e');
      } finally {
        _current = null;
      }
    }
  }

  void _wedge(String conversationId, Future<void>? handling) {
    if (conversationId.isEmpty || handling == null) return;
    _wedged[conversationId] = [];
    unawaited(handling.catchError((Object e) {
      debugPrint('wedged handler failed: $e');
    }).whenComplete(() {
      _queue.addAll(_wedged.remove(conversationId) ?? const []);
      _pump();
    }));
  }

  static bool _carriesNoCiphertext(String type) =>
      type == wire.EnvelopeType.typing ||
      type == wire.EnvelopeType.devicesChanged ||
      type == wire.EnvelopeType.deliveryStatus;
}
