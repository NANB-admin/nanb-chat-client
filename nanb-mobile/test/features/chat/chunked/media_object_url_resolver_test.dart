import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart' show registerFallbackValue;
import 'package:nanb_chat/core/crypto/media_cipher.dart';
import 'package:nanb_chat/core/platform/browser_blob_builder.dart';
import 'package:nanb_chat/features/chat/media_pipeline.dart';
import 'package:nanb_chat/features/chat/models/chat_message.dart';
import 'package:nanb_chat/features/chat/models/chunked_upload_session.dart';
import 'package:nanb_chat/features/chat/models/message_kind.dart';
import 'package:nanb_chat/features/chat/services/chunked_media_downloader.dart';
import 'package:nanb_chat/features/chat/services/chunked_media_uploader.dart';
import 'package:nanb_chat/features/chat/services/media_cache.dart';
import 'package:nanb_chat/features/chat/services/media_object_url_resolver.dart';
import 'package:nanb_chat/features/chat/video/video_thumbnail_generator.dart';
import 'package:nanb_chat/features/chat/video/video_thumbnail_loader.dart';

import 'chunked_test_support.dart';

class _NoThumbnails implements VideoThumbnailGenerator {
  @override
  Future<Uint8List?> generate(String videoPath) async => null;
}

/// Records what the browser would be handed, instead of creating real Blobs.
class _FakeBlobBuilder implements BrowserBlobBuilder {
  final List<List<int>> chunks = [];
  String? mimeSeen;
  String? urlToReturn = 'blob:fake-1';

  @override
  void add(List<int> chunk) => chunks.add(List<int>.from(chunk));

  @override
  String? finish(String mimeType) {
    mimeSeen = mimeType;
    return urlToReturn;
  }
}

void main() {
  late MockApi api;
  late FakeMediaServer server;
  late MediaPipeline pipeline;
  late MediaCache cache;
  late _FakeBlobBuilder builder;
  late MediaObjectUrlResolver resolver;
  final plain = List<int>.generate(25, (i) => i + 1);

  setUpAll(() {
    registerFallbackValue(<int>[]);
  });

  setUp(() {
    api = MockApi();
    server = FakeMediaServer(api);
    pipeline = MediaPipeline(api, delay: (_) async {});
    cache = MediaCache(
      media: pipeline,
      thumbnailLoader: VideoThumbnailLoader(generator: _NoThumbnails()),
    );
    builder = _FakeBlobBuilder();
    resolver = MediaObjectUrlResolver(
      cache: cache,
      downloader: ChunkedMediaDownloader(api, delay: (_) async {}),
      builderFactory: () => builder,
    );
  });

  /// A received large video whose manifest the cache has already discovered, as
  /// happens when the bubble first asks for its bytes.
  Future<ChatMessage> discoveredLargeVideo() async {
    final d = await ChunkedMediaUploader(api,
            chunkBytes: 10, delay: (_) async {})
        .upload(
      kind: MessageKind.video,
      source: BytesSource(plain),
      mimeType: 'video/mp4',
      session: ChunkedUploadSession(key: MediaCipher.newKey()),
    );
    final m = ChatMessage(
      envelopeId: 'env-1',
      conversationId: 'convo',
      senderDeviceId: 'dev',
      body: '',
      serverTs: DateTime.utc(2026, 11, 20),
      mine: false,
      kind: MessageKind.video,
      mediaId: d.mediaId,
      mediaKey: d.key,
      mediaSha256: d.sha256,
      mediaMime: d.mimeType,
      mediaSize: d.sizeBytes,
    );
    await cache.bytesFor(m);
    return m;
  }

  group('MediaObjectUrlResolver', () {
    test('hands the browser every chunk in order', () async {
      final m = await discoveredLargeVideo();

      await resolver.urlFor(m, mimeType: 'video/mp4');

      expect(builder.chunks.expand((c) => c).toList(), plain);
    });

    test('hands the browser one piece per chunk, not one big buffer', () async {
      final m = await discoveredLargeVideo();

      await resolver.urlFor(m, mimeType: 'video/mp4');

      expect(builder.chunks, hasLength(3));
    });

    test('returns the blob URL the browser produced', () async {
      final m = await discoveredLargeVideo();

      expect(await resolver.urlFor(m, mimeType: 'video/mp4'), 'blob:fake-1');
    });

    test('tells the browser the real media type', () async {
      final m = await discoveredLargeVideo();

      await resolver.urlFor(m, mimeType: 'video/mp4');

      expect(builder.mimeSeen, 'video/mp4');
    });

    test('reports chunk progress', () async {
      final m = await discoveredLargeVideo();
      final steps = <int>[];

      await resolver.urlFor(m,
          mimeType: 'video/mp4', onProgress: (done, total) => steps.add(done));

      expect(steps, [1, 2, 3]);
    });

    test('re-opening the same video does not download it again', () async {
      final m = await discoveredLargeVideo();
      await resolver.urlFor(m, mimeType: 'video/mp4');
      final before = server.getMediaCalls;

      await resolver.urlFor(m, mimeType: 'video/mp4');

      expect(server.getMediaCalls, before);
    });

    test('a message whose manifest is not known resolves to null', () async {
      final m = ChatMessage(
        envelopeId: 'env-unknown',
        conversationId: 'convo',
        senderDeviceId: 'dev',
        body: '',
        serverTs: DateTime.utc(2026, 11, 20),
        mine: false,
        kind: MessageKind.video,
      );

      expect(await resolver.urlFor(m, mimeType: 'video/mp4'), isNull);
    });

    test('a browser that refuses the Blob resolves to null', () async {
      final m = await discoveredLargeVideo();
      builder.urlToReturn = null;

      expect(await resolver.urlFor(m, mimeType: 'video/mp4'), isNull);
    });

    test('a failed chunk download is surfaced, not swallowed', () async {
      final m = await discoveredLargeVideo();
      server.failDownloadNumber = 2;

      await expectLater(
        resolver.urlFor(m, mimeType: 'video/mp4'),
        throwsA(anything),
      );
    });
  });
}
