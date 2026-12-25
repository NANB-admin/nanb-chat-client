import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Wraps [bytes] in a `blob:` object URL a media element can play. The caller
/// must [revokeObjectUrl] it when done. Returns null if the browser refused.
String? createObjectUrl(List<int> bytes, String mimeType) {
  try {
    final blob = web.Blob(
      [Uint8List.fromList(bytes).toJS].toJS,
      web.BlobPropertyBag(type: mimeType),
    );
    return web.URL.createObjectURL(blob);
  } catch (_) {
    return null;
  }
}

void revokeObjectUrl(String url) => web.URL.revokeObjectURL(url);
