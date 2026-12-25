import '../../../core/network/api_client.dart';
import 'device_cache.dart';

/// The server directory's sealing key for each device of a group member.
///
/// A group's stored member rows are not authoritative: older builds wrote the
/// account's key on every device, so a linked device could open nothing.
class GroupMemberDirectory {
  GroupMemberDirectory({
    required ApiClient api,
    required DeviceCache cache,
    DateTime Function() now = DateTime.now,
  })  : _api = api,
        _cache = cache,
        _now = now;

  /// How long a looked-up device list is trusted.
  static const Duration maxAge = Duration(minutes: 10);

  /// The least time between lookups of one account.
  static const Duration retryAfter = Duration(seconds: 30);

  final ApiClient _api;
  final DeviceCache _cache;
  final DateTime Function() _now;

  final Map<String, DateTime> _lastLookup = {};
  final Map<String, Future<void>> _inFlight = {};

  /// Empty when the directory doesn't know it.
  Future<List<int>> deviceKey(
      String accountId, String username, String deviceId) async {
    var key = _cached(accountId, deviceId);
    if (key.isEmpty ||
        _cache.peerDevicesStale(accountId, maxAge: maxAge, now: _now())) {
      await _refresh(accountId, username);
      key = _cached(accountId, deviceId);
    }
    return key;
  }

  List<int> _cached(String accountId, String deviceId) {
    for (final d in _cache.peerDevices(accountId)) {
      if (d.deviceId == deviceId) return d.x25519PubKey;
    }
    return const [];
  }

  Future<void> _refresh(String accountId, String username) {
    final running = _inFlight[accountId];
    if (running != null) return running;
    final last = _lastLookup[accountId];
    if (last != null && _now().difference(last) < retryAfter) {
      return Future<void>.value();
    }
    _lastLookup[accountId] = _now();
    return _inFlight[accountId] = () async {
      try {
        final account = await _api.lookupAccount(username);
        if (account.accountId == accountId) {
          _cache.setPeerDevices(accountId, account.devices, now: _now());
        }
      } catch (_) {/* offline: what is cached still stands */} finally {
        _inFlight.remove(accountId);
      }
    }();
  }
}
