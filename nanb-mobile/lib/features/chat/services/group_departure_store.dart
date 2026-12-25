import 'dart:convert';

import '../../../core/secure_storage/secure_storage.dart';
import '../models/pending_group_departure.dart';

/// The group departures whose removal is still owed, persisted so that closing
/// the app does not lose them.
class GroupDepartureStore {
  GroupDepartureStore({required SecureStorage storage}) : _storage = storage;

  static const String storageKey = 'group.departures';

  final SecureStorage _storage;

  /// Every read-modify-write runs after the one before it.
  Future<void> _tail = Future<void>.value();

  Future<void> put(PendingGroupDeparture departure) => _update((all) {
        final known = all.any((d) =>
            d.isSameAs(departure.conversationId, departure.accountId));
        if (!known) all.add(departure);
      });

  Future<void> remove(String conversationId, String accountId) => _update(
      (all) => all.removeWhere((d) => d.isSameAs(conversationId, accountId)));

  Future<void> removeGroup(String conversationId) => _update(
      (all) => all.removeWhere((d) => d.conversationId == conversationId));

  Future<List<PendingGroupDeparture>> load() async {
    await _tail;
    return _read();
  }

  Future<void> clear() {
    return _tail = _tail.then((_) async {
      try {
        await _storage.delete(storageKey);
      } catch (_) {/* best-effort */}
    });
  }

  Future<void> _update(void Function(List<PendingGroupDeparture>) change) {
    return _tail = _tail.then((_) async {
      final all = await _read();
      change(all);
      try {
        await _storage.putString(
            storageKey, jsonEncode([for (final d in all) d.toJson()]));
      } catch (_) {/* best-effort */}
    });
  }

  Future<List<PendingGroupDeparture>> _read() async {
    try {
      final raw = await _storage.getString(storageKey);
      if (raw == null || raw.isEmpty) return [];
      return [
        for (final entry in jsonDecode(raw) as List<Object?>)
          PendingGroupDeparture.fromJson(entry as Map<String, Object?>),
      ];
    } catch (_) {
      return [];
    }
  }
}
