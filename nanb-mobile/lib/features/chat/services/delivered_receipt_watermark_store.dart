import 'dart:async';
import 'dart:convert';

import '../../../core/secure_storage/secure_storage.dart';

/// Per conversation, how far `delivered` receipts are known to have gone out:
/// every inbound message whose server time (ms) is at or below the watermark
/// has had its receipt submitted successfully. Reconnect re-confirms only the
/// messages above it, instead of re-sending to every chat every time.
///
/// ONE SecureStorage JSON map (`{"<conversationId>": <ms>}`) — no database
/// column, so no schema migration. Watermarks only move forward.
class DeliveredReceiptWatermarkStore {
  DeliveredReceiptWatermarkStore(this._storage, {String key = storageKey})
      : _key = key;

  static const String storageKey = 'chat.delivered_receipt_watermarks';

  final SecureStorage _storage;
  final String _key;
  final Map<String, int> _watermarks = {};
  Future<void>? _loading;
  Future<void> _writeChain = Future<void>.value();

  /// Loads the persisted map once; later calls share the same future.
  Future<void> load() => _loading ??= _doLoad();

  Future<void> _doLoad() async {
    try {
      final raw = await _storage.getString(_key);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      for (final e in decoded.entries) {
        final id = e.key;
        final ms = e.value;
        if (id is String && ms is int) _watermarks[id] = ms;
      }
    } catch (_) {/* unreadable -> start empty; the next reconnect re-confirms */}
  }

  /// The watermark for [conversationId], or null when nothing is confirmed yet.
  Future<int?> watermarkOf(String conversationId) async {
    await load();
    return _watermarks[conversationId];
  }

  /// Moves [conversationId]'s watermark up to [ms]. Never moves it back.
  Future<void> advance(String conversationId, int ms) async {
    await load();
    final current = _watermarks[conversationId];
    if (current != null && current >= ms) return;
    _watermarks[conversationId] = ms;
    await _persist();
  }

  /// Drops every watermark (account switch / sign-out).
  Future<void> clear() async {
    _watermarks.clear();
    _loading = Future<void>.value();
    _writeChain = _writeChain.then((_) async {
      try {
        await _storage.delete(_key);
      } catch (_) {/* best-effort */}
    });
    await _writeChain;
  }

  Future<void> _persist() {
    final snapshot = jsonEncode(_watermarks);
    _writeChain = _writeChain.then((_) async {
      try {
        await _storage.putString(_key, snapshot);
      } catch (_) {/* best-effort; in-memory state stays authoritative */}
    });
    return _writeChain;
  }
}
