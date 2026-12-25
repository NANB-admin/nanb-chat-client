import 'dart:convert';

import '../../../core/secure_storage/secure_storage.dart';

/// Remembers the MLS envelopes whose decrypt was started and whose result is not
/// yet on disk.
///
/// Decrypting consumes the message key. If the app closes before the message is
/// saved, the redelivered envelope only answers "duplicate", which otherwise
/// looks like a harmless repeat. An id still listed from an earlier run says the
/// message was lost, so it can be asked for again.
class InterruptedDecryptLog {
  InterruptedDecryptLog({
    required SecureStorage storage,
    required Future<void> Function() durable,
    int maxEntries = 200,
  })  : _storage = storage,
        _durable = durable,
        _maxEntries = maxEntries;

  static const String storageKey = 'receive.unsaved_decrypts';

  final SecureStorage _storage;
  final Future<void> Function() _durable;
  final int _maxEntries;

  final Set<String> _open = {};
  final Set<String> _fromEarlierRun = {};
  Future<void>? _loading;
  Future<void> _tail = Future<void>.value();

  /// Call before decrypting; completes once the note is on disk.
  Future<void> begin(String envelopeId) async {
    await _ensureLoaded();
    _open.add(envelopeId);
    while (_open.length > _maxEntries) {
      _open.remove(_open.first);
    }
    await _persist();
  }

  /// Call once [envelopeId] has been handled. The note goes only after the
  /// result is on disk.
  Future<void> settle(String envelopeId) async {
    await _ensureLoaded();
    try {
      await _durable();
    } catch (_) {
      return;
    }
    _fromEarlierRun.remove(envelopeId);
    if (_open.remove(envelopeId)) await _persist();
  }

  /// Whether an earlier run decrypted [envelopeId] and closed before saving it.
  Future<bool> wasInterrupted(String envelopeId) async {
    await _ensureLoaded();
    return _fromEarlierRun.contains(envelopeId);
  }

  Future<void> _ensureLoaded() => _loading ??= _load();

  Future<void> _load() async {
    try {
      final raw = await _storage.getString(storageKey);
      if (raw == null || raw.isEmpty) return;
      final ids = (jsonDecode(raw) as List<Object?>).cast<String>();
      _open.addAll(ids);
      _fromEarlierRun.addAll(ids);
    } catch (_) {/* unreadable: nothing is known to be lost */}
  }

  Future<void> _persist() {
    return _tail = _tail.then((_) async {
      try {
        await _storage.putString(storageKey, jsonEncode(_open.toList()));
      } catch (_) {/* best-effort */}
    });
  }
}
