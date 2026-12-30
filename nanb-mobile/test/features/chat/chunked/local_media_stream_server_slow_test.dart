import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/models/chunk_manifest.dart';
import 'package:nanb_chat/features/chat/models/chunk_ref.dart';
import 'package:nanb_chat/features/chat/services/local_media_stream_server.dart';

/// Two chunks of 10 bytes: the file is bytes 0..19. Android's player abandons a
/// loopback read that is silent for 8 seconds, so a slow chunk must never leave
/// the connection quiet. The waits here are scaled down.
final _data = List<int>.generate(20, (i) => i);

ChunkManifest _manifest() => ChunkManifest(
      totalSize: 20,
      chunks: [
        for (var i = 0; i < 2; i++)
          ChunkRef(mediaId: 'm', sha256: List.filled(32, 0), size: 10),
      ],
    );

void main() {
  late List<Completer<List<int>>> chunks;
  late LocalMediaStreamServer server;
  late HttpClient client;
  late Uri url;

  setUp(() async {
    chunks = [Completer<List<int>>(), Completer<List<int>>()];
    server = LocalMediaStreamServer(
      manifest: _manifest(),
      fetchChunk: (i) => chunks[i].future,
      redirectAfter: const Duration(milliseconds: 100),
      dripEvery: const Duration(milliseconds: 40),
      holdBackBytes: 5,
      dripBytes: 1,
    );
    url = await server.start();
    client = HttpClient();
  });

  tearDown(() async {
    client.close(force: true);
    await server.close();
  });

  void release(int i) => chunks[i].complete(_data.sublist(i * 10, i * 10 + 10));

  Future<HttpClientResponse> get({bool follow = true}) async {
    final req = await client.getUrl(url);
    req.followRedirects = follow;
    return req.close();
  }

  test('redirects to itself while the first chunk is still loading', () async {
    final res = await get(follow: false);
    expect(
      [res.statusCode, res.headers.value(HttpHeaders.locationHeader)],
      [HttpStatus.temporaryRedirect, url.toString()],
    );
  });

  test('a player following the redirect gets the bytes once loaded', () async {
    Timer(const Duration(milliseconds: 150), () {
      release(0);
      release(1);
    });
    final res = await get();
    expect(await res.expand((b) => b).toList(), _data);
  });

  test('keeps sending bytes while the next chunk is still loading', () async {
    release(0);
    final res = await get();
    var deliveries = 0;
    final sub = res.listen((_) => deliveries++);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(deliveries, greaterThan(2));
    await sub.cancel();
    release(1);
  });

  test('the body is intact after waiting for a slow chunk', () async {
    release(0);
    Timer(const Duration(milliseconds: 150), () => release(1));
    final res = await get();
    expect(await res.expand((b) => b).toList(), _data);
  });
}
