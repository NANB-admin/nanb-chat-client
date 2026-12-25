import '../../../core/models/api_error.dart';
import '../../../core/network/api_client.dart';

/// Gets the fresh KeyPackages an own-device sweep needs, for ALL its
/// conversations at once: one package per (conversation, missing device).
///
/// Why: a phone hands a freshly linked web/phone its chats in the few seconds it
/// is left open. Fetching one package per conversation made each conversation
/// cost a round-trip first, so a phone backgrounded after ~5s handed over one
/// chat per visit (nanb-admin's web, 2026-11-13: 2 of 6 chats).
///
/// Prefers [claim] (N packages of one device, one call, touches no other
/// device). Falls back to repeating [lookupAll] (one package of EVERY device
/// per call) when no claim function is given or the server predates the route.
class OwnDeviceKeyPackagePool {
  OwnDeviceKeyPackagePool({
    required this.lookupAll,
    this.claim,
  });

  /// GET /accounts/{username}/key-packages: one package per active device.
  final Future<List<DeviceKeyPackageResult>> Function(String username)
      lookupAll;

  /// GET /accounts/me/devices/{deviceId}/key-packages?count=N, when available.
  final Future<List<DeviceKeyPackageResult>> Function(
      String deviceId, int count)? claim;

  /// Concurrency of the legacy fallback: stays inside the server's per-caller
  /// burst (20) so the fan-out isn't throttled into failures.
  static const int fallbackParallelism = 4;

  /// Set once the server answered the claim route with 404: stop trying it.
  bool _claimUnsupported = false;

  /// Packages keyed by device id, at most [needed] of each. Devices that have
  /// none come back absent or short; the caller backs off for those.
  Future<Map<String, List<List<int>>>> take({
    required String username,
    required Map<String, int> needed,
  }) async {
    final out = <String, List<List<int>>>{};
    final claimFn = claim;
    if (claimFn != null && !_claimUnsupported) {
      try {
        for (final entry in needed.entries) {
          if (entry.value <= 0) continue;
          final got = await claimFn(entry.key, entry.value);
          out[entry.key] = [
            for (final r in got)
              if (r.deviceId == entry.key) r.keyPackage,
          ];
        }
        return out;
      } on ApiError catch (e) {
        if (e.statusCode != 404) rethrow;
        _claimUnsupported = true;
        out.clear();
      }
    }
    return _takeByLookup(username, needed);
  }

  Future<Map<String, List<List<int>>>> _takeByLookup(
      String username, Map<String, int> needed) async {
    final out = <String, List<List<int>>>{};
    int stillNeeded() => needed.entries
        .where((e) => (out[e.key]?.length ?? 0) < e.value)
        .length;
    var rounds = 0;
    final maxRounds =
        needed.values.fold<int>(0, (m, v) => v > m ? v : m);
    while (rounds < maxRounds && stillNeeded() > 0) {
      final batch = (maxRounds - rounds).clamp(1, fallbackParallelism);
      rounds += batch;
      final results =
          await Future.wait([for (var i = 0; i < batch; i++) lookupAll(username)]);
      var progressed = false;
      for (final result in results) {
        for (final r in result) {
          final want = needed[r.deviceId];
          if (want == null) continue;
          final have = out.putIfAbsent(r.deviceId, () => <List<int>>[]);
          if (have.length < want) {
            have.add(r.keyPackage);
            progressed = true;
          }
        }
      }
      // Every needed device ran dry: more lookups would only burn siblings'.
      if (!progressed) break;
    }
    return out;
  }
}
