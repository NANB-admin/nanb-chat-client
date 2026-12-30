import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:nanb_chat/features/chat/models/chat_message.dart';
import 'package:nanb_chat/features/chat/models/chunk_manifest.dart';
import 'package:nanb_chat/features/chat/models/chunk_ref.dart';
import 'package:nanb_chat/features/chat/services/chunked_media_downloader.dart';
import 'package:nanb_chat/features/chat/services/media_cache.dart';
import 'package:nanb_chat/features/chat/services/whole_media_loader.dart';

class _Cache extends Mock implements MediaCache {}

class _Downloader extends Mock implements ChunkedMediaDownloader {}

void main() {
  final manifest = ChunkManifest(totalSize: 4, chunks: [
    ChunkRef(mediaId: 'a', sha256: List.filled(32, 1), size: 2),
    ChunkRef(mediaId: 'b', sha256: List.filled(32, 2), size: 2),
  ]);
  final message = ChatMessage(
    envelopeId: 'env-1',
    conversationId: 'c1',
    senderDeviceId: 'd1',
    body: '',
    serverTs: DateTime.utc(2026),
    mine: false,
    mediaKey: List.filled(32, 7),
  );

  test('joins the pieces of a video that was sent in pieces', () async {
    final cache = _Cache();
    final downloader = _Downloader();
    when(() => cache.bytesFor(message)).thenAnswer((_) async => null);
    when(() => cache.manifestFor('env-1')).thenReturn(manifest);
    for (final (index, part) in [
      (0, [1, 2]),
      (1, [3, 4]),
    ]) {
      when(() => downloader.fetchChunk(
          manifest: manifest,
          key: message.mediaKey!,
          index: index)).thenAnswer((_) async => part);
    }

    final bytes = await WholeMediaLoader(cache: cache, downloader: downloader)
        .load(message);

    expect(bytes, [1, 2, 3, 4]);
  });
}
