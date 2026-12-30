import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart' show registerFallbackValue;
import 'package:nanb_chat/core/crypto/media_cipher.dart';
import 'package:nanb_chat/features/chat/media_pipeline.dart';
import 'package:nanb_chat/features/chat/models/chat_message.dart';
import 'package:nanb_chat/features/chat/models/chunked_upload_session.dart';
import 'package:nanb_chat/features/chat/models/message_kind.dart';
import 'package:nanb_chat/features/chat/services/chunked_media_uploader.dart';
import 'package:nanb_chat/features/chat/services/media_cache.dart';
import 'package:nanb_chat/features/chat/video/video_thumbnail_generator.dart';
import 'package:nanb_chat/features/chat/video/video_thumbnail_loader.dart';

import 'chunked_test_support.dart';

class _RecordingThumbnails implements VideoThumbnailGenerator {
  final List<String> sources = [];

  @override
  Future<Uint8List?> generate(String videoPath) async {
    sources.add(videoPath);
    return Uint8List.fromList([9]);
  }
}

void main() {
  setUpAll(() => registerFallbackValue(<int>[]));

  test('decodes a video sent in pieces from its stream', () async {
    final api = MockApi();
    FakeMediaServer(api);
    final thumbnails = _RecordingThumbnails();
    final cache = MediaCache(
      media: MediaPipeline(api, delay: (_) async {}),
      thumbnailLoader: VideoThumbnailLoader(generator: thumbnails),
      openVideoStream: (_) async => (
        url: Uri.parse('http://127.0.0.1:1/video.mp4'),
        close: () async {},
      ),
    );
    final d = await ChunkedMediaUploader(api,
            chunkBytes: 10, delay: (_) async {})
        .upload(
      kind: MessageKind.video,
      source: BytesSource(List<int>.generate(25, (i) => i)),
      mimeType: 'video/mp4',
      session: ChunkedUploadSession(key: MediaCipher.newKey()),
    );

    await cache.thumbnailFor(ChatMessage(
      envelopeId: 'env-1',
      conversationId: 'c1',
      senderDeviceId: 'd1',
      body: '',
      serverTs: DateTime.utc(2026),
      mine: false,
      kind: MessageKind.video,
      mediaId: d.mediaId,
      mediaKey: d.key,
      mediaSha256: d.sha256,
      mediaMime: d.mimeType,
      mediaSize: d.sizeBytes,
    ));

    expect(thumbnails.sources, ['http://127.0.0.1:1/video.mp4']);
  });
}
