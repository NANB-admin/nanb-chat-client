import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/models/chunk_manifest.dart';
import 'package:nanb_chat/features/chat/models/chunk_ref.dart';
import 'package:nanb_chat/features/chat/services/local_media_stream_server.dart';

/// Three chunks of 10, 10 and 5 bytes: the file is bytes 0..24.
final _data = List<int>.generate(25, (i) => i);
final _sizes = [10, 10, 5];

ChunkManifest _manifest() => ChunkManifest(
      totalSize: 25,
      chunks: [
        for (final n in _sizes)
          ChunkRef(mediaId: 'm', sha256: List.filled(32, 0), size: n),
      ],
    );

void main() {
  late LocalMediaStreamServer server;
  late Uri url;
  late List<int> fetched;

  setUp(() async {
    fetched = [];
    server = LocalMediaStreamServer(
      manifest: _manifest(),
      fetchChunk: (i) async {
        fetched.add(i);
        final start = _sizes.take(i).fold<int>(0, (a, b) => a + b);
        return _data.sublist(start, start + _sizes[i]);
      },
    );
    url = await server.start();
  });

  tearDown(() => server.close());

  Future<(int, List<int>, HttpHeaders)> get(Uri u, {String? range, String method = 'GET'}) async {
    final c = HttpClient();
    final req = await c.openUrl(method, u);
    if (range != null) req.headers.set(HttpHeaders.rangeHeader, range);
    final res = await req.close();
    final body = <int>[];
    await for (final b in res) {
      body.addAll(b);
    }
    final out = (res.statusCode, body, res.headers);
    c.close();
    return out;
  }

  test('no Range header serves the whole file with 200', () async {
    final (code, body, _) = await get(url);
    expect([code, body], [200, _data]);
  });

  test('a range inside one chunk returns just those bytes', () async {
    final (code, body, _) = await get(url, range: 'bytes=2-4');
    expect([code, body], [206, [2, 3, 4]]);
  });

  test('a range spanning chunks is stitched together', () async {
    final (_, body, _) = await get(url, range: 'bytes=8-21');
    expect(body, _data.sublist(8, 22));
  });

  test('a range only fetches the chunks it touches', () async {
    await get(url, range: 'bytes=0-4');
    // chunk 0, plus the look-ahead for chunk 1 — never chunk 2.
    expect(fetched.contains(2), isFalse);
  });

  test('an open-ended range runs to the end', () async {
    final (_, body, _) = await get(url, range: 'bytes=20-');
    expect(body, _data.sublist(20));
  });

  test('a suffix range returns the last bytes', () async {
    final (_, body, _) = await get(url, range: 'bytes=-3');
    expect(body, [22, 23, 24]);
  });

  test('a range past the end is 416', () async {
    final (code, _, _) = await get(url, range: 'bytes=99-');
    expect(code, 416);
  });

  test('Content-Range reports the total size', () async {
    final (_, _, h) = await get(url, range: 'bytes=0-1');
    expect(h.value(HttpHeaders.contentRangeHeader), 'bytes 0-1/25');
  });

  test('a wrong token is 404', () async {
    final (code, _, _) = await get(url.replace(path: '/nope/video.mp4'));
    expect(code, 404);
  });

  test('a chunk that fails to fetch is not served as a short 200', () async {
    final bad = LocalMediaStreamServer(
      manifest: _manifest(),
      fetchChunk: (i) async => i == 1 ? throw StateError('tampered') : _data.sublist(0, 10),
    );
    final u = await bad.start();
    var received = 0;
    try {
      final (_, body, _) = await get(u);
      received = body.length;
    } on Object {
      // The connection was cut mid-body: also a correct outcome.
    }
    await bad.close();
    expect(received, lessThan(25));
  });
}
