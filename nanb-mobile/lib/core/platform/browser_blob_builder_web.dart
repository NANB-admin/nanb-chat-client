import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'browser_blob_builder_base.dart';

BrowserBlobBuilder createBrowserBlobBuilder() => _WebBlobBuilder();

class _WebBlobBuilder implements BrowserBlobBuilder {
  final List<web.Blob> _parts = <web.Blob>[];

  @override
  void add(List<int> chunk) {
    // The chunk becomes its own Blob immediately, so the Dart-side bytes can be
    // garbage-collected before the next chunk is downloaded.
    _parts.add(web.Blob([Uint8List.fromList(chunk).toJS].toJS));
  }

  @override
  String? finish(String mimeType) {
    try {
      final parts = <JSAny>[for (final p in _parts) p];
      final blob = web.Blob(
        parts.toJS,
        web.BlobPropertyBag(type: mimeType),
      );
      return web.URL.createObjectURL(blob);
    } catch (_) {
      return null;
    }
  }
}
