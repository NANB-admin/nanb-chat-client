import 'dart:async';
import 'dart:convert';

import '../../../core/secure_storage/secure_storage.dart';
import '../models/owed_history_request.dart';

/// Gets back a message this device decrypted but never saved, by asking the
/// account's other devices to replay its chat.
///
/// The chat is written down before the envelope is acked, so closing the app
/// can't lose the intent. It is asked twice, [resendAfter] apart: a device that
/// replayed the chat moments ago ignores the first request.
class LostMessageRecovery {
  LostMessageRecovery({
    required SecureStorage storage,
    required Future<bool> Function(String conversationId) request,
    DateTime Function() now = DateTime.now,
    this.resendAfter = const Duration(minutes: 3),
  })  : _storage = storage,
        _request = request,
        _now = now;

  static const String storageKey = 'receive.owed_history';

  final SecureStorage _storage;
  final Future<bool> Function(String) _request;
  final DateTime Function() _now;
  final Duration resendAfter;

  Future<void> _tail = Future<void>.value();

  /// Records that [conversationId] lost a message. Completes once that is on
  /// disk; the request itself goes out later, so this is safe to await inside
  /// the conversation lock.
  Future<void> add(String conversationId) async {
    await _update((owed) => owed[conversationId] = OwedHistoryRequest(
        lastSentMs: owed[conversationId]?.lastSentMs ?? 0));
    unawaited(Future(drain));
  }

  /// Sends whatever requests are due. Never call it from inside the
  /// conversation lock: a request takes it.
  Future<void> drain() =>
      _draining = _draining.then((_) => _drain()).catchError((Object _) {});

  Future<void> _draining = Future<void>.value();

  Future<void> _drain() async {
    await _tail;
    for (final entry in (await _read()).entries) {
      final owed = entry.value;
      final nowMs = _now().millisecondsSinceEpoch;
      if (nowMs - owed.lastSentMs < resendAfter.inMilliseconds) {
        continue;
      }
      if (!await _request(entry.key)) continue;
      await _update((all) {
        if (owed.sends >= 1) {
          all.remove(entry.key);
        } else {
          all[entry.key] = OwedHistoryRequest(sends: 1, lastSentMs: nowMs);
        }
      });
    }
  }

  Future<void> clear() => _tail = _tail.then((_) async {
        try {
          await _storage.delete(storageKey);
        } catch (_) {/* best-effort */}
      });

  Future<void> _update(void Function(Map<String, OwedHistoryRequest>) change) =>
      _tail = _tail.then((_) async {
        final owed = await _read();
        change(owed);
        try {
          await _storage.putString(storageKey,
              jsonEncode(owed.map((id, o) => MapEntry(id, o.toJson()))));
        } catch (_) {/* best-effort */}
      });

  Future<Map<String, OwedHistoryRequest>> _read() async {
    try {
      final raw = await _storage.getString(storageKey);
      if (raw == null || raw.isEmpty) return {};
      return (jsonDecode(raw) as Map<String, Object?>).map((id, o) => MapEntry(
          id, OwedHistoryRequest.fromJson(o as Map<String, Object?>)));
    } catch (_) {
      return {};
    }
  }
}
