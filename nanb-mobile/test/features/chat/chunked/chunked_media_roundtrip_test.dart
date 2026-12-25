import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart' show registerFallbackValue;
import 'package:nanb_chat/core/crypto/media_cipher.dart';
import 'package:nanb_chat/core/models/api_error.dart';
import 'package:nanb_chat/features/chat/media_pipeline.dart';
import 'package:nanb_chat/features/chat/models/chunked_media_exception.dart';
import 'package:nanb_chat/features/chat/models/chunked_media_limits.dart';
import 'package:nanb_chat/features/chat/models/chunked_upload_session.dart';
import 'package:nanb_chat/features/chat/models/message_kind.dart';
import 'package:nanb_chat/features/chat/services/chunked_media_downloader.dart';
import 'package:nanb_chat/features/chat/services/chunked_media_uploader.dart';
import 'package:nanb_chat/features/chat/services/media_chunk_source.dart';

import 'chunked_test_support.dart';

const _smallChunk = 10;

void main() {
  late MockApi api;
  late FakeMediaServer server;
  late ChunkedMediaUploader uploader;
  late ChunkedMediaDownloader downloader;
  final plain = List<int>.generate(25, (i) => i + 1);

  setUpAll(() {
    registerFallbackValue(<int>[]);
  });

  setUp(() {
    api = MockApi();
    server = FakeMediaServer(api);
    uploader =
        ChunkedMediaUploader(api, chunkBytes: _smallChunk, delay: (_) async {});
    downloader = ChunkedMediaDownloader(api, delay: (_) async {});
  });

  Future<MediaDescriptor> uploadAll({
    ChunkedUploadSession? session,
    MediaChunkSource? source,
    List<String>? audience,
  }) =>
      uploader.upload(
        kind: MessageKind.video,
        source: source ?? BytesSource(plain),
        mimeType: 'video/mp4',
        session: session ?? ChunkedUploadSession(key: MediaCipher.newKey()),
        authorizedAccountIds: audience,
      );

  Future<ChunkedMediaException> fetchManifest(MediaDescriptor d) async {
    final pipeline = MediaPipeline(api, delay: (_) async {});
    try {
      await pipeline.download(d);
    } on ChunkedMediaException catch (e) {
      return e;
    }
    throw StateError('expected a ChunkedMediaException');
  }

  group('ChunkedMediaUploader', () {
    test('stores a 25-byte file as 3 chunk objects plus 1 manifest', () async {
      await uploadAll();

      expect(server.objectCount, 4);
    });

    test('the descriptor reports the real total size, not the manifest size',
        () async {
      final d = await uploadAll();

      expect(d.sizeBytes, 25);
    });

    test('the descriptor keeps the real mime type', () async {
      final d = await uploadAll();

      expect(d.mimeType, 'video/mp4');
    });

    test('the descriptor keeps the media kind', () async {
      final d = await uploadAll();

      expect(d.kind, MessageKind.video);
    });

    test('every blob is registered as opaque octet-stream', () async {
      await uploadAll();

      expect(server.initMimes.toSet(), {'application/octet-stream'});
    });

    test('the download audience is applied to every chunk and the manifest',
        () async {
      await uploadAll(audience: const ['acct-1', 'acct-2']);

      expect(
        server.initAudiences.every((a) => a?.join(',') == 'acct-1,acct-2'),
        isTrue,
      );
    });

    test('a source larger than the maximum is refused', () async {
      final huge = BytesSource(const [1],
          claimedLength: ChunkedMediaLimits.maxTotalBytes + 1);

      await expectLater(uploadAll(source: huge), throwsStateError);
    });

    test('a source larger than the maximum uploads nothing', () async {
      final huge = BytesSource(const [1],
          claimedLength: ChunkedMediaLimits.maxTotalBytes + 1);
      await uploadAll(source: huge).then((_) {}, onError: (_) {});

      expect(server.objectCount, 0);
    });

    test('an empty source is refused', () async {
      await expectLater(
          uploadAll(source: BytesSource(const [])), throwsStateError);
    });

    test('a failed chunk upload keeps the chunks that already landed',
        () async {
      server.failPutNumber = 2;
      final session = ChunkedUploadSession(key: MediaCipher.newKey());

      await expectLater(uploadAll(session: session), throwsA(isA<ApiError>()));

      expect(session.done, hasLength(1));
    });

    test('resuming after a failure does not re-upload finished chunks',
        () async {
      server.failPutNumber = 2;
      final session = ChunkedUploadSession(key: MediaCipher.newKey());
      await expectLater(uploadAll(session: session), throwsA(isA<ApiError>()));

      await uploadAll(session: session);

      // 3 chunks + 1 manifest, no duplicate of chunk 0.
      expect(server.objectCount, 4);
    });
  });

  group('MediaPipeline.download', () {
    test('a chunked descriptor surfaces its manifest instead of media bytes',
        () async {
      final d = await uploadAll();

      final e = await fetchManifest(d);

      expect(e.manifest.chunks, hasLength(3));
    });

    test('ordinary media still downloads as bytes', () async {
      final pipeline = MediaPipeline(api, delay: (_) async {});
      final d = await pipeline.upload(
        kind: MessageKind.file,
        plaintext: utf8.encode('plain old file'),
        mimeType: 'text/plain',
      );

      expect(await pipeline.download(d), utf8.encode('plain old file'));
    });
  });

  group('ChunkedMediaDownloader', () {
    test('reassembles the original bytes in order', () async {
      final d = await uploadAll();
      final manifest = (await fetchManifest(d)).manifest;
      final sink = ListSink(<int>[]);

      await downloader.download(manifest: manifest, key: d.key, out: sink);

      expect(sink.out, plain);
    });

    test('reports progress after each chunk', () async {
      final d = await uploadAll();
      final manifest = (await fetchManifest(d)).manifest;
      final steps = <int>[];

      await downloader.download(
        manifest: manifest,
        key: d.key,
        out: ListSink(<int>[]),
        onProgress: (done, total) => steps.add(done),
      );

      expect(steps, [1, 2, 3]);
    });

    test('two chunks swapped on the server fail the integrity check',
        () async {
      final d = await uploadAll();
      final manifest = (await fetchManifest(d)).manifest;
      final a = manifest.chunks[0].mediaId;
      final b = manifest.chunks[1].mediaId;
      final tmp = server.blobs[a]!;
      server.blobs[a] = server.blobs[b]!;
      server.blobs[b] = tmp;

      await expectLater(
        downloader.download(
          manifest: manifest,
          key: d.key,
          out: ListSink(<int>[]),
        ),
        throwsStateError,
      );
    });

    test('a chunk decrypted with the wrong key is rejected', () async {
      final d = await uploadAll();
      final manifest = (await fetchManifest(d)).manifest;

      await expectLater(
        downloader.download(
          manifest: manifest,
          key: MediaCipher.newKey(),
          out: ListSink(<int>[]),
        ),
        throwsA(anything),
      );
    });
  });
}
