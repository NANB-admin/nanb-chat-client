import 'dart:collection';
import 'dart:convert';

import '../../../core/secure_storage/secure_storage.dart';
import '../models/chat_message.dart';

/// Remembers which messages the user removed, so a copy that arrives again (a
/// sender's resend, a sibling's history replay) is not put back.
///
/// A message is known by its envelope id and by (sender device, the sender's own
/// message id), which stays the same across resends. Bounded: the oldest entries
/// go first.
class DeletedMessageLog {
  DeletedMessageLog(this._storage, {int capacity = _defaultCapacity})
      : _capacity = capacity;

  static const String storageKey = 'receive.deleted_messages';

  /// Entries, up to two per message.
  static const int _defaultCapacity = 10000;

  final SecureStorage _storage;
  final int _capacity;

  final LinkedHashSet<String> _entries = LinkedHashSet<String>();
  Future<void>? _loading;
  Future<void> _tail = Future<void>.value();

  /// The most messages worth remembering at once.
  int get messageLimit => _capacity;

  /// Records [messages], given oldest first. Completes once they are on disk.
  Future<void> remember(Iterable<ChatMessage> messages) async {
    await _ensureLoaded();
    var changed = false;
    for (final m in messages) {
      final outbox = m.outboxId;
      final clientMsgId = m.clientMsgId ??
          (outbox != null && outbox.isNotEmpty ? outbox : null);
      if (_add(_envelopeEntry(m.envelopeId))) changed = true;
      if (clientMsgId != null &&
          _add(_senderEntry(m.senderDeviceId, clientMsgId))) {
        changed = true;
      }
    }
    if (changed) await _persist();
  }

  Future<bool> contains({
    required String envelopeId,
    required String senderDeviceId,
    String? clientMsgId,
  }) async {
    await _ensureLoaded();
    return _entries.contains(_envelopeEntry(envelopeId)) ||
        (clientMsgId != null &&
            _entries.contains(_senderEntry(senderDeviceId, clientMsgId)));
  }

  Future<void> clear() async {
    await _ensureLoaded();
    _entries.clear();
    await (_tail = _tail.then((_) async {
      try {
        await _storage.delete(storageKey);
      } catch (_) {/* best-effort */}
    }));
  }

  String _envelopeEntry(String envelopeId) => 'e|$envelopeId';

  String _senderEntry(String senderDeviceId, String clientMsgId) =>
      'c|$senderDeviceId|$clientMsgId';

  /// Whether [entry] was new.
  bool _add(String entry) {
    if (!_entries.add(entry)) return false;
    while (_entries.length > _capacity) {
      _entries.remove(_entries.first);
    }
    return true;
  }

  Future<void> _ensureLoaded() => _loading ??= _load();

  Future<void> _load() async {
    try {
      final raw = await _storage.getString(storageKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is List) _entries.addAll(decoded.whereType<String>());
    } catch (_) {/* unreadable: nothing is known to be deleted */}
  }

  Future<void> _persist() => _tail = _tail.then((_) async {
        try {
          await _storage.putString(storageKey, jsonEncode(_entries.toList()));
        } catch (_) {/* best-effort; memory still holds it for this run */}
      });
}
