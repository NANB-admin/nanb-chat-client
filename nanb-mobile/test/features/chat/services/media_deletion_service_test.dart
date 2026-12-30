import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:nanb_chat/core/crypto/media_cipher.dart';
import 'package:nanb_chat/core/models/api_error.dart';
import 'package:nanb_chat/core/network/api_client.dart';
import 'package:nanb_chat/core/network/media_delete_api.dart';
import 'package:nanb_chat/core/secure_storage/secure_storage.dart';
import 'package:nanb_chat/features/chat/models/chat_message.dart';
import 'package:nanb_chat/features/chat/models/chunk_manifest.dart';
import 'package:nanb_chat/features/chat/models/chunk_ref.dart';
import 'package:nanb_chat/features/chat/models/message_kind.dart';
import 'package:nanb_chat/features/chat/services/media_deletion_service.dart';

class _Api extends Mock implements ApiClient, MediaDeleteApi {}

void main() {
  late _Api api;
  late SecureStorage storage;
  late MediaDeletionService service;
  final key = MediaCipher.newKey();

  ChatMessage message({bool mine = true, int size = 1024}) => ChatMessage(
        envelopeId: 'e1',
        conversationId: 'c1',
        senderDeviceId: 'd1',
        body: '',
        serverTs: DateTime.utc(2026),
        mine: mine,
        kind: MessageKind.video,
        mediaId: 'm-1',
        mediaKey: key,
        mediaSize: size,
      );

  List<String> deleted() =>
      verify(() => api.deleteMedia(captureAny())).captured.cast<String>();

  setUp(() {
    api = _Api();
    storage = SecureStorageInMemory();
    service = MediaDeletionService(api: api, storage: storage);
    when(() => api.deleteMedia(any())).thenAnswer((_) async {});
  });

  test('deletes the server copy of your own media', () async {
    await service.delete(message());

    expect(deleted(), ['m-1']);
  });

  test('leaves media someone else sent', () async {
    await service.delete(message(mine: false));

    verifyNever(() => api.deleteMedia(any()));
  });

  test('deletes every chunk of a large video before its manifest', () async {
    final manifest = ChunkManifest(totalSize: 2, chunks: [
      ChunkRef(mediaId: 'chunk-1', sha256: List.filled(32, 1), size: 1),
      ChunkRef(mediaId: 'chunk-2', sha256: List.filled(32, 2), size: 1),
    ]).encode();
    final blob = await MediaCipher.encryptWithKey(manifest, key);
    when(() => api.getMedia('m-1')).thenAnswer((_) async => MediaDownload(
          downloadUrl: 'u',
          downloadExpiry: DateTime.utc(2030),
          mimeType: 'application/octet-stream',
          sizeBytes: blob.length,
        ));
    when(() => api.getBytesFromUrl('u')).thenAnswer((_) async => blob);

    await service.delete(message(size: 200 * 1024 * 1024));

    expect(deleted(), ['chunk-1', 'chunk-2', 'm-1']);
  });

  test('retries a deletion that failed while offline', () async {
    when(() => api.deleteMedia(any()))
        .thenThrow(ApiError(code: 'network', message: 'offline'));
    await service.delete(message());
    clearInteractions(api);
    when(() => api.deleteMedia(any())).thenAnswer((_) async {});

    await MediaDeletionService(api: api, storage: storage).flush();

    expect(deleted(), ['m-1']);
  });

  test('keeps a deletion for a server that cannot delete yet', () async {
    when(() => api.deleteMedia(any())).thenThrow(
        ApiError(code: 'network', message: 'no route', statusCode: 404));
    await service.delete(message());
    clearInteractions(api);
    when(() => api.deleteMedia(any())).thenAnswer((_) async {});

    await service.flush();

    expect(deleted(), ['m-1']);
  });

  test('does not download a video that was sent whole', () async {
    when(() => api.getMedia('m-1')).thenAnswer((_) async => MediaDownload(
          downloadUrl: 'u',
          downloadExpiry: DateTime.utc(2030),
          mimeType: 'video/mp4',
          sizeBytes: 60 * 1024 * 1024,
        ));

    await service.delete(message(size: 60 * 1024 * 1024));

    verifyNever(() => api.getBytesFromUrl(any()));
  });

  test('gives up on a deletion the server refuses', () async {
    when(() => api.deleteMedia(any())).thenThrow(
        ApiError(code: 'forbidden', message: 'no', statusCode: 403));
    await service.delete(message());
    clearInteractions(api);

    await service.flush();

    verifyNever(() => api.deleteMedia(any()));
  });
}
