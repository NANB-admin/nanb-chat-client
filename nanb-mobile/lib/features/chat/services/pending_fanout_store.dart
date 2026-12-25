import 'dart:convert';

import '../../../core/network/api_client.dart';
import '../../../core/secure_storage/secure_storage.dart';
import '../models/pending_fanout_leg.dart';

/// The fan-out copies still owed to a recipient device, persisted so that
/// closing the app does not lose them. Bounded by count and age.
class PendingFanoutStore {
  PendingFanoutStore({
    required SecureStorage storage,
    DateTime Function() now = DateTime.now,
    int maxEntries = 500,
    Duration maxAge = const Duration(days: 30),
  })  : _storage = storage,
        _now = now,
        _maxEntries = maxEntries,
        _maxAge = maxAge;

  static const String storageKey = 'send.pending_fanout';

  final SecureStorage _storage;
  final DateTime Function() _now;
  final int _maxEntries;
  final Duration _maxAge;

  /// Every read-modify-write runs after the one before it.
  Future<void> _tail = Future<void>.value();
  int _sequence = 0;

  /// Persists [payload] and returns the id to [remove] it with.
  Future<String> add(
    SubmitMessagePayload payload, {
    String? clientMsgId,
    String? envelopeId,
  }) async {
    final nowMs = _now().millisecondsSinceEpoch;
    final id = '${_now().microsecondsSinceEpoch}-${_sequence++}';
    await _update((legs) {
      legs.add(PendingFanoutLeg(
          id: id,
          createdAtMs: nowMs,
          payload: payload,
          clientMsgId: clientMsgId,
          envelopeId: envelopeId));
      if (legs.length > _maxEntries) {
        legs.removeRange(0, legs.length - _maxEntries);
      }
    });
    return id;
  }

  Future<void> remove(String id) =>
      _update((legs) => legs.removeWhere((leg) => leg.id == id));

  /// The owed copies, oldest first.
  Future<List<PendingFanoutLeg>> load() async {
    await _tail;
    final oldest = _now().subtract(_maxAge).millisecondsSinceEpoch;
    return [
      for (final leg in await _read())
        if (leg.createdAtMs >= oldest) leg,
    ];
  }

  Future<void> clear() {
    return _tail = _tail.then((_) async {
      try {
        await _storage.delete(storageKey);
      } catch (_) {/* best-effort */}
    });
  }

  Future<void> _update(void Function(List<PendingFanoutLeg>) change) {
    return _tail = _tail.then((_) async {
      final legs = await _read();
      change(legs);
      try {
        await _storage.putString(
            storageKey, jsonEncode([for (final leg in legs) leg.toJson()]));
      } catch (_) {/* best-effort; the in-memory retry still runs */}
    });
  }

  Future<List<PendingFanoutLeg>> _read() async {
    try {
      final raw = await _storage.getString(storageKey);
      if (raw == null || raw.isEmpty) return [];
      return [
        for (final entry in jsonDecode(raw) as List<Object?>)
          PendingFanoutLeg.fromJson(entry as Map<String, Object?>),
      ];
    } catch (_) {
      return [];
    }
  }
}
