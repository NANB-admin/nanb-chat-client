import 'dart:convert';

import '../../../core/secure_storage/secure_storage.dart';
import '../models/contact_record.dart';

/// Keeps every [ContactRecord] in one SecureStorage JSON list (no database
/// column, so no schema migration). Reads are synchronous once [load] has
/// completed; writes are serialized.
class ContactRecordStore {
  ContactRecordStore(this._storage);

  static const String storageKey = 'chat.contact_records';

  final SecureStorage _storage;
  final Map<String, ContactRecord> _records = {};
  Future<void>? _loading;
  bool _loaded = false;
  Future<void> _writeChain = Future<void>.value();

  bool get isLoaded => _loaded;

  Iterable<ContactRecord> get all => _records.values;

  ContactRecord? of(String peerAccountId) => _records[peerAccountId];

  Future<void> load() => _loading ??= _doLoad();

  Future<void> _doLoad() async {
    try {
      final raw = await _storage.getString(storageKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final entry in decoded.whereType<Map<Object?, Object?>>()) {
            final record = ContactRecord.fromJson(entry);
            if (record != null) _records[record.peerAccountId] = record;
          }
        }
      }
    } catch (_) {/* unreadable -> start empty; chats re-record themselves */}
    _loaded = true;
  }

  /// Updates memory at once and persists in the background.
  void put(ContactRecord record) {
    if (_records[record.peerAccountId] == record) return;
    _records[record.peerAccountId] = record;
    _persist();
  }

  Future<void> clear() {
    _records.clear();
    _writeChain = _writeChain.then((_) async {
      try {
        await _storage.delete(storageKey);
      } catch (_) {/* best-effort */}
    });
    return _writeChain;
  }

  /// Completes when every write so far has reached storage.
  Future<void> flush() => _writeChain;

  void _persist() {
    _writeChain = _writeChain.then((_) async {
      try {
        await _storage.putString(storageKey,
            jsonEncode([for (final r in _records.values) r.toJson()]));
      } catch (_) {/* best-effort; in-memory state stays authoritative */}
    });
  }
}
