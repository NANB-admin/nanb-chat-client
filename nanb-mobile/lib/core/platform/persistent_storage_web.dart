import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Requests persistent storage so the browser won't silently evict the
/// IndexedDB holding the session + keys under storage pressure. Best-effort:
/// a denial (or an old browser) just leaves default behaviour. Never throws.
Future<void> requestPersistentStorage() async {
  try {
    await web.window.navigator.storage.persist().toDart;
  } catch (_) {/* best-effort */}
}
