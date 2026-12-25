import 'chunk_ref.dart';

/// Progress of one large upload, kept in memory so a retry RESUMES instead of
/// starting over: the AES key is fixed for the whole object and [done] holds
/// every chunk that already reached the server.
class ChunkedUploadSession {
  ChunkedUploadSession({required this.key});

  /// The per-object AES-256 key shared by every chunk and the manifest.
  final List<int> key;

  /// Chunks already uploaded, in order.
  final List<ChunkRef> done = <ChunkRef>[];
}
