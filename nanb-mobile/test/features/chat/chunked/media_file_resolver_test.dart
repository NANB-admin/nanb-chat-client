import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart' show registerFallbackValue;
import 'package:nanb_chat/core/crypto/media_cipher.dart';
import 'package:nanb_chat/features/chat/media_pipeline.dart';
import 'package:nanb_chat/features/chat/models/chat_message.dart';
import 'package:nanb_chat/features/chat/models/chunked_upload_session.dart';
import 'package:nanb_chat/features/chat/models/message_kind.dart';
import 'package:nanb_chat/features/chat/services/chunked_media_downloader.dart';
import 'package:nanb_chat/features/chat/services/chunked_media_uploader.dart';
import 'package:nanb_chat/features/chat/services/media_cache.dart';
import 'package:nanb_chat/features/chat/services/media_file_resolver.dart';
import 'package:nanb_chat/features/chat/services/temp_media_store.dart';
import 'package:nanb_chat/features/chat/video/video_thumbnail_generator.dart';
import 'package:nanb_chat/features/chat/video/video_thumbnail_loader.dart';

import 'chunked_test_support.dart';

class _NoThumbnails implements VideoThumbnailGenerator {
  @override
  Future<Uint8List?> generate(String videoPath) async => null;
}

ChatMessage _messageFor(MediaDescriptor d, {String envelopeId = 'env-1'}) =>
    ChatMessage(
      envelopeId: envelopeId,
      conversationId: 'convo',
      senderDeviceId: 'dev',
      body: '',
      serverTs: DateTime.utc(2026, 11, 20),
      mine: false,
      kind: d.kind,
      mediaId: d.mediaId,
      mediaKey: d.key,
      mediaSha256: d.sha256,
      mediaMime: d.mimeType,
      mediaSize: d.sizeBytes,
    );

void main() {
  late MockApi api;
  late FakeMediaServer server;
  late MediaPipeline pipeline;
  late MediaCache cache;
  late Directory tmp;
  late MediaFileResolver resolver;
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
    tmp = Directory.systemTemp.createTempSync('nanb_resolver');
    resolver = MediaFileResolver(
      cache: cache,
      downloader: ChunkedMediaDownloader(api, delay: (_) async {}),
      tempStore: TempMediaStoreImpl(tempDirProvider: () async => tmp),
    );
  });

  tearDown(() => tmp.deleteSync(recursive: true));

  Future<ChatMessage> largeVideo() async {
    final d = await ChunkedMediaUploader(api,
            chunkBytes: 10, delay: (_) async {})
        .upload(
      kind: MessageKind.video,
      source: BytesSource(plain),
      mimeType: 'video/mp4',
      session: ChunkedUploadSession(key: MediaCipher.newKey()),
    );
    return _messageFor(d);
  }

  group('MediaCache with a large video', () {
    test('bytesFor returns null instead of the manifest text', () async {
      final m = await largeVideo();

      expect(await cache.bytesFor(m), isNull);
    });

    test('bytesFor remembers the manifest it found', () async {
      final m = await largeVideo();
      await cache.bytesFor(m);

      expect(cache.manifestFor(m.envelopeId)!.chunks, hasLength(3));
    });

    test('a second bytesFor does not download the manifest again', () async {
      final m = await largeVideo();
      await cache.bytesFor(m);
      final before = server.getMediaCalls;

      await cache.bytesFor(m);

      expect(server.getMediaCalls, before);
    });

    test('evicting the message forgets its manifest', () async {
      final m = await largeVideo();
      await cache.bytesFor(m);

      cache.evict(m.envelopeId);

      expect(cache.manifestFor(m.envelopeId), isNull);
    });

    test('the video thumbnail is simply absent rather than an error', () async {
      final m = await largeVideo();

      expect(await cache.thumbnailFor(m), isNull);
    });
  });

  group('MediaFileResolver', () {
    test('streams a large video into a file with the original bytes',
        () async {
      final m = await largeVideo();

      final path = await resolver.fileFor(m, label: 'video.mp4');

      expect(File(path!).readAsBytesSync(), plain);
    });

    test('leaves no partial file behind after a successful download',
        () async {
      final m = await largeVideo();

      final path = await resolver.fileFor(m, label: 'video.mp4');

      expect(File('$path.part').existsSync(), isFalse);
    });

    test('names the file under the temp-media prefix for sweeping', () async {
      final m = await largeVideo();

      final path = await resolver.fileFor(m, label: 'video.mp4');

      expect(
        File(path!).uri.pathSegments.last,
        startsWith(TempMediaStoreImpl.filePrefix),
      );
    });

    test('reports chunk progress while downloading', () async {
      final m = await largeVideo();
      final steps = <int>[];

      await resolver.fileFor(m,
          label: 'video.mp4', onProgress: (done, total) => steps.add(done));

      expect(steps, [1, 2, 3]);
    });

    test('re-opening a finished large video does not download it again',
        () async {
      final m = await largeVideo();
      await resolver.fileFor(m, label: 'video.mp4');
      final before = server.getMediaCalls;

      await resolver.fileFor(m, label: 'video.mp4');

      expect(server.getMediaCalls, before);
    });

    test('a download that fails leaves no file at the final path', () async {
      final m = await largeVideo();
      server.failDownloadNumber = 3; // manifest, chunk 1, then chunk 2 fails

      await resolver.fileFor(m, label: 'video.mp4').then((_) {}, onError: (_) {});

      final leftovers = tmp.listSync().map((e) => e.path).toList();
      expect(leftovers, isEmpty);
    });

    test('a failed download can be retried and then succeeds', () async {
      final m = await largeVideo();
      server.failDownloadNumber = 3;
      await resolver.fileFor(m, label: 'video.mp4').then((_) {}, onError: (_) {});

      final path = await resolver.fileFor(m, label: 'video.mp4');

      expect(File(path!).readAsBytesSync(), plain);
    });

    test('ordinary media is written out as a file too', () async {
      final d = await pipeline.upload(
        kind: MessageKind.video,
        plaintext: utf8.encode('a small video'),
        mimeType: 'video/mp4',
      );

      final path = await resolver.fileFor(_messageFor(d), label: 'video.mp4');

      expect(File(path!).readAsStringSync(), 'a small video');
    });

    test('a message with no media descriptor resolves to null', () async {
      final m = ChatMessage(
        envelopeId: 'env-x',
        conversationId: 'convo',
        senderDeviceId: 'dev',
        body: '',
        serverTs: DateTime.utc(2026, 11, 20),
        mine: false,
        kind: MessageKind.video,
      );

      expect(await resolver.fileFor(m, label: 'video.mp4'), isNull);
    });
  });
}
