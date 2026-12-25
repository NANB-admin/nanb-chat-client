import '../../core/models/turn_credentials.dart';
import 'models/call_ice_config.dart';

/// Loads the call ICE config (TURN relay credentials) with a small retry.
///
/// The credentials fetch rides the same — possibly cold — Tor path as the rest
/// of the app, so a single transient failure otherwise dooms the whole call to a
/// relay-only config with no servers, which can never connect (it just hangs in
/// "Connecting…"). Retrying briefly recovers a flaky fetch; if every attempt
/// fails this THROWS so the caller fails the call FAST with a clear error
/// instead of hanging.
Future<CallIceConfig> loadCallIceConfig(
  Future<TurnCredentials> Function() fetch, {
  int attempts = 3,
  Duration Function(int attempt) backoff = _defaultBackoff,
}) async {
  assert(attempts >= 1);
  Object? lastError;
  for (var attempt = 0; attempt < attempts; attempt++) {
    try {
      final c = await fetch();
      return CallIceConfig(
        iceServers: [
          {'urls': orderTurnUrls(c.urls), 'username': c.username, 'credential': c.credential},
        ],
      );
    } catch (e) {
      lastError = e;
      if (attempt < attempts - 1) await Future<void>.delayed(backoff(attempt));
    }
  }
  throw StateError(
      'turn: credentials unavailable after $attempts attempts: $lastError');
}

/// Orders TURN urls UDP first, then plain TCP, then TLS (`turns:`) last, so ICE
/// gathers and checks the lowest-latency relay path first and only falls back to
/// a TCP/TLS relay (head-of-line blocking => seconds of audio delay under loss)
/// when UDP is blocked. Stable within a class; nothing is dropped, so
/// `turns:...:443` stays available as the last-resort fallback.
List<String> orderTurnUrls(List<String> urls) {
  int rank(String u) {
    final lower = u.toLowerCase();
    if (lower.startsWith('turns:')) return 2;
    if (lower.contains('transport=tcp')) return 1;
    return 0;
  }

  final indexed = urls.asMap().entries.toList()
    ..sort((a, b) {
      final r = rank(a.value).compareTo(rank(b.value));
      return r != 0 ? r : a.key.compareTo(b.key);
    });
  return [for (final e in indexed) e.value];
}

/// Linear backoff: 400ms, 800ms, 1200ms, … — short enough to keep call setup
/// snappy, long enough to ride out a brief Tor/network hiccup.
Duration _defaultBackoff(int attempt) =>
    Duration(milliseconds: 400 * (attempt + 1));
