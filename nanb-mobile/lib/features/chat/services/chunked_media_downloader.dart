import 'dart:async';

import '../../../core/crypto/media_cipher.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/transient_retry.dart';
import '../models/chunk_manifest.dart';

/// Fetches the chunks of a large media object one at a time, decrypts and
/// verifies each, and hands the plaintext to a sink — so the whole file is
/// never in memory, only the chunk in flight.
class ChunkedMediaDownloader {
  ChunkedMediaDownloader(
    this._api, {
    Future<void> Function(Duration)? delay,
  }) : _retry = TransientRetry(delay: delay);

  final ApiClient _api;
  final TransientRetry _retry;

  /// Streams every chunk of [manifest], in order, into [out]. Throws
  /// [StateError] if a chunk's length or SHA-256 doesn't match the manifest
  /// (tampered, swapped or reordered), and propagates a GCM failure for a
  /// chunk that was altered in transit. [onProgress] reports chunks completed.
  Future<void> download({
    required ChunkManifest manifest,
    required List<int> key,
    required StreamSink<List<int>> out,
    void Function(int doneChunks, int totalChunks)? onProgress,
  }) async {
    for (var i = 0; i < manifest.chunks.length; i++) {
      out.add(await fetchChunk(manifest: manifest, key: key, index: i));
      onProgress?.call(i + 1, manifest.chunks.length);
    }
  }

  /// Fetches, decrypts and verifies ONE chunk — what progressive playback needs
  /// to serve any byte range without downloading the whole file first.
  Future<List<int>> fetchChunk({
    required ChunkManifest manifest,
    required List<int> key,
    required int index,
  }) async {
    final ref = manifest.chunks[index];
    final pointer = await _retry.run(() => _api.getMedia(ref.mediaId));
    final cipher =
        await _retry.run(() => _api.getBytesFromUrl(pointer.downloadUrl));
    final plain = await MediaCipher.decrypt(ciphertext: cipher, key: key);
    if (plain.length != ref.size) {
      throw StateError('media: chunk $index has the wrong length');
    }
    final sha = await MediaCipher.sha256(plain);
    if (!_listEq(sha, ref.sha256)) {
      throw StateError('media: chunk $index failed its integrity check');
    }
    return plain;
  }

  static bool _listEq(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
