import 'dart:convert';

import '../../../core/crypto/media_cipher.dart';
import '../../../core/models/api_error.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/media_delete_api.dart';
import '../../../core/secure_storage/secure_storage.dart';
import '../models/chat_message.dart';
import '../models/chunk_manifest.dart';
import '../models/chunked_media_limits.dart';
import '../models/message_kind.dart';
import '../models/pending_media_deletion.dart';

/// Removes the server copy of your own media when its message is deleted for
/// everyone. A deletion that can't be done now (offline) is remembered and
/// retried by [flush]; anything never deleted still expires with retention.
class MediaDeletionService {
  MediaDeletionService({
    required ApiClient api,
    required SecureStorage storage,
  })  : _api = api,
        _storage = storage;

  static const storageKey = 'media.pending_deletions';

  final ApiClient _api;
  final SecureStorage _storage;

  /// Serialises access to the stored queue.
  Future<void> _tail = Future<void>.value();

  Future<void> delete(ChatMessage message) {
    final mediaId = message.mediaId;
    final key = message.mediaKey;
    if (!message.mine || mediaId == null || mediaId.isEmpty || key == null) {
      return Future<void>.value();
    }
    final entry = PendingMediaDeletion(
      mediaId: mediaId,
      key: key,
      chunked: _mayBeChunked(message),
    );
    return _serially(() async {
      await _save([...await _load(), entry]);
      await _drain();
    });
  }

  Future<void> flush() => _serially(_drain);

  static bool _mayBeChunked(ChatMessage m) {
    final size = m.mediaSize ?? 0;
    return size > ChunkedMediaLimits.maxSingleBlobBytes ||
        (m.kind == MessageKind.video &&
            size > ChunkedMediaLimits.streamingThresholdBytes);
  }

  Future<void> _serially(Future<void> Function() task) =>
      _tail = _tail.then((_) => task()).catchError((Object _) {});

  Future<void> _drain() async {
    final api = _api;
    if (api is! MediaDeleteApi) return;
    final deleter = api as MediaDeleteApi;
    final pending = await _load();
    if (pending.isEmpty) return;
    final remaining = <PendingMediaDeletion>[];
    for (final entry in pending) {
      try {
        if (entry.chunked) {
          final ids = await _chunkIds(entry);
          // The manifest is already gone: nothing left to find the chunks by.
          if (ids == null) continue;
          for (final id in ids) {
            await deleter.deleteMedia(id);
          }
        }
        await deleter.deleteMedia(entry.mediaId);
      } on ApiError catch (e) {
        // Only "not yours" is final. Deleting something already gone succeeds,
        // so a 404 here means the server has no delete endpoint yet.
        if (e.statusCode != 403) remaining.add(entry);
      } catch (_) {
        remaining.add(entry);
      }
    }
    await _save(remaining);
  }

  /// The chunk objects listed by the manifest, or null when the manifest no
  /// longer exists.
  Future<List<String>?> _chunkIds(PendingMediaDeletion entry) async {
    final MediaDownload pointer;
    try {
      pointer = await _api.getMedia(entry.mediaId);
    } on ApiError catch (e) {
      if (e.statusCode == 404 || e.statusCode == 410) return null;
      rethrow;
    }
    // Too big to be a manifest: a video sent whole, so there are no pieces and
    // nothing worth downloading.
    if (pointer.sizeBytes > ChunkedMediaLimits.maxManifestBytes + 28) {
      return const [];
    }
    final plaintext = await MediaCipher.decrypt(
      ciphertext: await _api.getBytesFromUrl(pointer.downloadUrl),
      key: entry.key,
    );
    final manifest = ChunkManifest.tryDecode(plaintext);
    return [for (final chunk in manifest?.chunks ?? const []) chunk.mediaId];
  }

  Future<List<PendingMediaDeletion>> _load() async {
    final raw = await _storage.getString(storageKey);
    if (raw == null) return const [];
    return [
      for (final entry in jsonDecode(raw) as List<dynamic>)
        PendingMediaDeletion.fromJson(entry as Map<String, dynamic>),
    ];
  }

  Future<void> _save(List<PendingMediaDeletion> entries) => entries.isEmpty
      ? _storage.delete(storageKey)
      : _storage.putString(
          storageKey, jsonEncode([for (final e in entries) e.toJson()]));
}
