import 'dart:convert';

import '../../../core/secure_storage/secure_storage.dart';

/// The emoji picked most recently on this device, newest first.
class RecentEmojiStore {
  RecentEmojiStore({required SecureStorage storage}) : _storage = storage;

  static const String storageKey = 'emoji.recent';
  static const int limit = 12;

  final SecureStorage _storage;

  /// Every write runs after the one before it, so quick picks are not lost.
  Future<void> _tail = Future<void>.value();

  Future<List<String>> load() async {
    await _tail;
    return _read();
  }

  Future<void> record(String emoji) {
    return _tail = _tail.then((_) async {
      final next = [emoji, ...(await _read()).where((e) => e != emoji)];
      try {
        await _storage.putString(
            storageKey, jsonEncode(next.take(limit).toList()));
      } catch (_) {/* best-effort */}
    });
  }

  Future<List<String>> _read() async {
    try {
      final raw = await _storage.getString(storageKey);
      if (raw == null || raw.isEmpty) return [];
      return [for (final e in jsonDecode(raw) as List<Object?>) e as String];
    } catch (_) {
      return [];
    }
  }
}
