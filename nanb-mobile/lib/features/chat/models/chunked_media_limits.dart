/// Size rules for chunked ("large") media.
///
/// A media object is stored as ONE encrypted blob, which the server caps at
/// [maxSingleBlobBytes]. Anything bigger is split into [chunkBytes] pieces,
/// each stored as its own independent media object, and stitched back together
/// by an encrypted manifest (see `ChunkManifest`). Nothing server-side knows or
/// cares that the objects belong together.
class ChunkedMediaLimits {
  ChunkedMediaLimits._();

  /// The server's per-object ceiling (NANB_MEDIA_MAX_SIZE_MB). Media at or below
  /// this stays on the single-blob path.
  static const int maxSingleBlobBytes = 100 * 1024 * 1024;

  /// Plaintext bytes per chunk. Small enough that one chunk uploads inside the
  /// request send-timeout even over built-in Tor (~50 KB/s), and keeps the peak
  /// memory of a transfer to a few chunks rather than the whole file.
  static const int chunkBytes = 8 * 1024 * 1024;

  /// Videos above this are sent in [streamingChunkBytes] pieces even though they
  /// would fit in one blob, so a recipient can start playing before the whole
  /// file has arrived.
  static const int streamingThresholdBytes = 20 * 1024 * 1024;

  /// Piece size for a video that is chunked only to make it stream.
  static const int streamingChunkBytes = 4 * 1024 * 1024;

  /// Whether a video of [bytes] is sent in pieces. A view-once video stays one
  /// blob when it fits: it is opened from memory and never streamed.
  static bool sendsChunked(int bytes, {bool viewOnce = false}) =>
      bytes > maxSingleBlobBytes ||
      (!viewOnce && bytes > streamingThresholdBytes);

  /// Piece size for a file of [totalBytes].
  static int chunkBytesFor(int totalBytes) =>
      totalBytes > maxSingleBlobBytes ? chunkBytes : streamingChunkBytes;

  /// Largest file the app will send through the chunked path.
  static const int maxTotalBytes = 512 * 1024 * 1024;

  /// Most chunks a manifest may list. A little above `maxTotalBytes / chunkBytes`
  /// so a peer using a smaller chunk size still fits; it exists to bound a
  /// hostile manifest.
  static const int maxChunks = 256;

  /// Largest manifest plaintext a receiver will try to parse.
  static const int maxManifestBytes = 256 * 1024;

  /// Largest total a RECEIVER will assemble on disk, so a hostile manifest
  /// can't make a phone fill its storage.
  static const int maxReceiveBytes = 1024 * 1024 * 1024;
}
