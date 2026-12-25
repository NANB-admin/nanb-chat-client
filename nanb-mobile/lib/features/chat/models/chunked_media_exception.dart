import 'chunk_manifest.dart';

/// Thrown by `MediaPipeline.download` when the blob a descriptor points at is a
/// chunk MANIFEST rather than the media itself — i.e. this is a large object
/// that must be streamed to disk chunk by chunk instead of held in memory.
/// Carries the parsed [manifest] so the caller doesn't fetch it twice.
class ChunkedMediaException implements Exception {
  const ChunkedMediaException(this.manifest);

  final ChunkManifest manifest;

  @override
  String toString() =>
      'ChunkedMediaException(${manifest.chunks.length} chunks, '
      '${manifest.totalSize} bytes)';
}
