/// Random-access, read-only view of the bytes of a large file — just enough for
/// the chunked uploader to pull one [start, end) slice at a time without ever
/// holding the whole file in memory.
abstract interface class MediaChunkSource {
  /// Total length in bytes.
  Future<int> length();

  /// Bytes in the half-open range [start, end). May return fewer bytes only if
  /// the underlying file shrank; the uploader treats that as an error.
  Future<List<int>> read(int start, int end);

  /// Frees whatever backs this source (e.g. the picker's cache copy) once the
  /// upload no longer needs it. Best-effort; never throws.
  Future<void> release();
}
