import '../../../core/crypto/media_cipher.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/transient_retry.dart';
import '../media_pipeline.dart';
import '../models/chunk_manifest.dart';
import '../models/chunk_ref.dart';
import '../models/chunked_media_limits.dart';
import '../models/chunked_upload_session.dart';
import '../models/message_kind.dart';
import 'media_chunk_source.dart';

/// Uploads a file too big for one media object as a series of independent
/// chunk objects plus an encrypted manifest, holding at most one chunk in
/// memory at a time.
///
/// Every chunk is a normal media upload (`/media/init` + PUT) of up to
/// [ChunkedMediaLimits.chunkBytes] bytes, so the server needs no new endpoint.
/// All chunks and the manifest share the object's key; each is encrypted with
/// its own random nonce. The returned descriptor points at the MANIFEST, so the
/// rest of the app handles it like any other media message.
///
/// A [ChunkedUploadSession] makes the upload resumable: a retry after a failure
/// continues from the first chunk that never landed.
class ChunkedMediaUploader {
  ChunkedMediaUploader(
    this._api, {
    Duration? Function()? ttlProvider,
    Future<void> Function(Duration)? delay,
    int? chunkBytes,
  })  : _ttlProvider = ttlProvider,
        _chunkBytes = chunkBytes,
        _retry = TransientRetry(delay: delay);

  final ApiClient _api;
  final TransientRetry _retry;
  final Duration? Function()? _ttlProvider;
  /// Fixed piece size; null picks one from the file's size.
  final int? _chunkBytes;

  /// MIME for chunk and manifest blobs: they are opaque ciphertext whatever the
  /// media inside is.
  static const String _blobMime = 'application/octet-stream';

  Future<MediaDescriptor> upload({
    required MessageKind kind,
    required MediaChunkSource source,
    required String mimeType,
    required ChunkedUploadSession session,
    String? filename,
    List<String>? authorizedAccountIds,
  }) async {
    final total = await source.length();
    if (total <= 0) {
      throw StateError('chunked upload: empty source');
    }
    if (total > ChunkedMediaLimits.maxTotalBytes) {
      throw StateError('chunked upload: source exceeds the maximum size');
    }
    final chunkBytes = _chunkBytes ?? ChunkedMediaLimits.chunkBytesFor(total);
    final count = (total + chunkBytes - 1) ~/ chunkBytes;

    for (var i = session.done.length; i < count; i++) {
      final start = i * chunkBytes;
      final end = start + chunkBytes > total ? total : start + chunkBytes;
      final plain = await source.read(start, end);
      if (plain.length != end - start) {
        throw StateError('chunked upload: source changed while uploading');
      }
      final id = await _putBlob(
        plain: plain,
        key: session.key,
        authorizedAccountIds: authorizedAccountIds,
      );
      session.done.add(ChunkRef(
        mediaId: id,
        sha256: await MediaCipher.sha256(plain),
        size: plain.length,
      ));
    }

    final manifestPlain =
        ChunkManifest(totalSize: total, chunks: List.of(session.done)).encode();
    final manifestId = await _putBlob(
      plain: manifestPlain,
      key: session.key,
      authorizedAccountIds: authorizedAccountIds,
    );
    return MediaDescriptor(
      kind: kind,
      mediaId: manifestId,
      key: session.key,
      sha256: await MediaCipher.sha256(manifestPlain),
      sizeBytes: total,
      mimeType: mimeType,
      filename: filename,
    );
  }

  /// Encrypts [plain] under [key], registers it with the server and uploads it,
  /// retrying both network legs through the shared transient-failure policy.
  /// Returns the new media id.
  Future<String> _putBlob({
    required List<int> plain,
    required List<int> key,
    required List<String>? authorizedAccountIds,
  }) async {
    final cipher = await MediaCipher.encryptWithKey(plain, key);
    final cipherSha = await MediaCipher.sha256(cipher);
    final ttl = _ttlProvider?.call();
    final init = await _retry.run(() => _api.initMediaUpload(
          sha256: cipherSha,
          sizeBytes: cipher.length,
          mimeType: _blobMime,
          ttlSeconds: ttl?.inSeconds,
          authorizedAccountIds: authorizedAccountIds,
        ));
    await _retry.run(() => _api.putBytesToUrl(
          url: init.uploadUrl,
          bytes: cipher,
          mimeType: _blobMime,
        ));
    return init.mediaId;
  }
}
