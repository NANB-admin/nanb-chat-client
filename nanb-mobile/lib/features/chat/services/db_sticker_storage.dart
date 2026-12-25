import 'dart:convert';

import '../../../core/db/web/models/web_db_write.dart';
import '../../../core/db/web/models/web_row.dart';
import '../../../core/db/web/web_db_store.dart';
import 'sticker_storage.dart';

/// [StickerStorage] on a [WebDbStore], which in the browser is an encrypted
/// IndexedDB database. Everything is read once and then kept in memory, with
/// each change written through.
class DbStickerStorage implements StickerStorage {
  DbStickerStorage(this._store, {DateTime Function() now = DateTime.now})
      : _now = now;

  final WebDbStore _store;
  final DateTime Function() _now;

  static const _table = 'stickers';
  static const _bytes = 'b';
  static const _modified = 'm';

  Future<Map<String, WebRow>>? _loading;

  Future<Map<String, WebRow>> _rows() async {
    final loading = _loading ??= _load();
    try {
      return await loading;
    } catch (_) {
      _loading = null; // Let a later call try again.
      rethrow;
    }
  }

  Future<Map<String, WebRow>> _load() async {
    try {
      final snapshot = await _store.loadAll();
      return {...?snapshot[_table]};
    } on WebDbUnreadableException {
      // Unreadable (lost key, corruption): nothing in it can be recovered, and
      // other devices can send the stickers again.
      await _store.destroy();
      return {};
    }
  }

  @override
  Future<List<String>> names() async => (await _rows()).keys.toList();

  @override
  Future<List<int>?> read(String name) async {
    final encoded = (await _rows())[name]?[_bytes];
    return encoded is String ? base64Decode(encoded) : null;
  }

  @override
  Future<void> write(String name, List<int> bytes) async {
    final rows = await _rows();
    final row = <String, Object?>{
      _bytes: base64Encode(bytes),
      _modified: _now().millisecondsSinceEpoch,
    };
    await _store.applyWrites([WebDbWrite(_table, name, row)]);
    rows[name] = row;
  }

  @override
  Future<DateTime> modifiedAt(String name) async {
    final ms = (await _rows())[name]?[_modified];
    return DateTime.fromMillisecondsSinceEpoch(ms is int ? ms : 0);
  }

  @override
  Future<void> delete(String name) async {
    final rows = await _rows();
    await _store.applyWrites([WebDbWrite(_table, name, null)]);
    rows.remove(name);
  }

  @override
  Future<void> clear() async {
    await _store.clear();
    _loading = null;
  }
}
