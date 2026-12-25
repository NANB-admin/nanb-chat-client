import 'dart:async';

import 'socks_proxy.dart';
import 'startup_timeline.dart';

/// Warms the path to the server at app start with one tiny request, so the
/// WebSocket handshake that follows a moment later does not pay for a cold path:
/// DNS, the device's TLS trust store, and above all the CDN edge's connection to
/// the server's region (several long round trips when the user is far from it
/// and the edge has no warm connection). Clearnet only: with Tor on, a direct
/// request would leak the very thing Tor hides.
class ConnectionPrewarmer {
  const ConnectionPrewarmer._();

  static const Duration _timeout = Duration(seconds: 3);

  /// Whether a direct warm-up request is appropriate: Tor must not be the
  /// transport, and the target must be a plain internet https/http URL.
  static bool isEligible({required bool torActive, required String baseUrl}) {
    if (torActive) return false;
    final uri = Uri.tryParse(baseUrl);
    if (uri == null || !uri.hasAuthority) return false;
    if (uri.scheme != 'https' && uri.scheme != 'http') return false;
    return !uri.host.endsWith('.onion');
  }

  /// Fires `GET /health` and discards the answer. Never throws.
  static Future<void> warm(String baseUrl) async {
    try {
      final uri = Uri.parse(baseUrl).replace(path: '/health', query: '');
      final client = buildHttpClient(null);
      try {
        final request = await client.getUrl(uri).timeout(_timeout);
        final response = await request.close().timeout(_timeout);
        await response.drain<void>().timeout(_timeout);
        StartupTimeline.mark('prewarm: server path warm');
      } finally {
        client.close(force: true);
      }
    } catch (_) {
      // Best effort: the real connection attempt reports any genuine failure.
    }
  }
}
