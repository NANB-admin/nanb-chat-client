import 'dart:async';

/// Keeps a chat's receives and its history wipes apart, so a message is never
/// stored (and acked) only to be wiped a moment later, or bring a deleted chat
/// back.
///
/// Not the conversation lock: a wipe must not wait behind the chat's sends,
/// which hold that lock across the network.
class InboundWipeBarrier {
  InboundWipeBarrier({Duration patience = const Duration(seconds: 10)})
      : _patience = patience;

  /// How long a wipe waits for a receive that may be stuck.
  final Duration _patience;

  final Map<String, Completer<void>> _receiving = {};
  final Map<String, Future<void>> _wiping = {};

  /// Runs [body], which stores what arrived for [conversationId]. Receives of
  /// one chat must already be one at a time.
  Future<T> receive<T>(String conversationId, Future<T> Function() body) async {
    while (_wiping[conversationId] != null) {
      await _wiping[conversationId];
    }
    final done = Completer<void>();
    _receiving[conversationId] = done;
    try {
      return await runZoned(body, zoneValues: {this: done});
    } finally {
      _receiving.remove(conversationId);
      done.complete();
    }
  }

  /// Runs [body], which removes history of [conversationId]. Safe to call from
  /// inside a receive of that chat.
  Future<void> wipe(String conversationId, Future<void> Function() body) async {
    final done = Completer<void>();
    final previous = _wiping[conversationId];
    final all = previous == null
        ? done.future
        : Future.wait([previous, done.future]).then((_) {});
    _wiping[conversationId] = all;
    try {
      final receiving = _receiving[conversationId];
      if (receiving != null && !identical(Zone.current[this], receiving)) {
        await receiving.future.timeout(_patience, onTimeout: () {});
      }
      await body();
    } finally {
      done.complete();
      if (identical(_wiping[conversationId], all)) {
        _wiping.remove(conversationId);
      }
    }
  }
}
