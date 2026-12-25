@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/platform/browser_blob_builder.dart';
import 'package:nanb_chat/core/platform/browser_object_url.dart';
import 'package:web/web.dart' as web;

/// Reads a `blob:` URL back through the browser, exactly as a media element
/// would, and returns its bytes.
Future<Uint8List> _fetchBytes(String url) async {
  final response = await web.window.fetch(url.toJS).toDart;
  final buffer = await response.arrayBuffer().toDart;
  return buffer.toDart.asUint8List();
}

void main() {
  group('BrowserBlobBuilder (real browser)', () {
    test('joins the chunks, in order, into one blob', () async {
      final b = createBrowserBlobBuilder()
        ..add(<int>[1, 2, 3])
        ..add(<int>[4, 5])
        ..add(<int>[6]);

      final url = b.finish('video/mp4')!;

      expect(await _fetchBytes(url), <int>[1, 2, 3, 4, 5, 6]);
      revokeObjectUrl(url);
    });

    test('the blob carries the requested media type', () async {
      final b = createBrowserBlobBuilder()..add(<int>[1, 2, 3]);

      final url = b.finish('video/mp4')!;
      final response = await web.window.fetch(url.toJS).toDart;

      expect(response.headers.get('content-type'), 'video/mp4');
      revokeObjectUrl(url);
    });

    test('a chunk added as a growable list is copied, not aliased', () async {
      final chunk = <int>[9, 9, 9];
      final b = createBrowserBlobBuilder()..add(chunk);
      chunk[0] = 0; // mutating the source afterwards must not change the blob

      final url = b.finish('video/mp4')!;

      expect(await _fetchBytes(url), <int>[9, 9, 9]);
      revokeObjectUrl(url);
    });

    test('a multi-megabyte blob round-trips intact', () async {
      final b = createBrowserBlobBuilder();
      const chunkSize = 1024 * 1024;
      for (var i = 0; i < 4; i++) {
        b.add(Uint8List(chunkSize)..fillRange(0, chunkSize, i + 1));
      }

      final url = b.finish('video/mp4')!;
      final bytes = await _fetchBytes(url);

      expect(bytes.length, 4 * chunkSize);
      expect(
        [bytes[0], bytes[chunkSize], bytes[2 * chunkSize], bytes.last],
        [1, 2, 3, 4],
      );
      revokeObjectUrl(url);
    });
  });
}
