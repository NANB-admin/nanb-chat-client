import 'dart:convert';

import 'chunk_ref.dart';
import 'chunked_media_limits.dart';

/// The ordered list of chunks that make up one large media object.
///
/// It is stored like any other media blob (encrypted under the same key as its
/// chunks), and the chat message's descriptor points at THIS blob. That is the
/// whole trick: descriptors, the message store, forwarding and the server are
/// all unchanged, and the manifest's order and per-chunk hashes are authenticated
/// by the descriptor's own SHA-256 (which travels inside the E2EE message).
///
/// Plaintext layout: `NANBCHK1\n` followed by a compact JSON object.
class ChunkManifest {
  const ChunkManifest({required this.totalSize, required this.chunks});

  /// Prefix that marks a decrypted blob as a manifest rather than real media.
  static const String magic = 'NANBCHK1\n';

  /// Sum of every chunk's plaintext length — the real media size.
  final int totalSize;
  final List<ChunkRef> chunks;

  List<int> encode() => utf8.encode(
        '$magic${jsonEncode({
              'v': 1,
              'total': totalSize,
              'chunks': [for (final c in chunks) c.toJson()],
            })}',
      );

  /// Parses [plaintext] when it is a manifest; returns null when it is ordinary
  /// media. Throws [FormatException] when it claims to be a manifest but is
  /// malformed or exceeds the receiver's limits.
  static ChunkManifest? tryDecode(List<int> plaintext) {
    final prefix = utf8.encode(magic);
    if (plaintext.length <= prefix.length ||
        plaintext.length > ChunkedMediaLimits.maxManifestBytes) {
      return null;
    }
    for (var i = 0; i < prefix.length; i++) {
      if (plaintext[i] != prefix[i]) return null;
    }
    final Map<String, dynamic> decoded;
    try {
      final parsed = jsonDecode(utf8.decode(plaintext.sublist(prefix.length)));
      if (parsed is! Map<String, dynamic>) {
        throw const FormatException('chunk manifest: malformed');
      }
      decoded = parsed;
    } on FormatException {
      throw const FormatException('chunk manifest: malformed');
    }
    final total = decoded['total'];
    final rawChunks = decoded['chunks'];
    if (decoded['v'] != 1 || total is! int || rawChunks is! List<dynamic>) {
      throw const FormatException('chunk manifest: unsupported version');
    }
    if (rawChunks.isEmpty || rawChunks.length > ChunkedMediaLimits.maxChunks) {
      throw const FormatException('chunk manifest: bad chunk count');
    }
    final chunks = <ChunkRef>[];
    var sum = 0;
    for (final raw in rawChunks) {
      if (raw is! Map<String, dynamic>) {
        throw const FormatException('chunk manifest: malformed chunk');
      }
      final ref = ChunkRef.fromJson(raw);
      if (ref.size > ChunkedMediaLimits.maxSingleBlobBytes) {
        throw const FormatException('chunk manifest: chunk too large');
      }
      sum += ref.size;
      chunks.add(ref);
    }
    if (sum != total || total > ChunkedMediaLimits.maxReceiveBytes) {
      throw const FormatException('chunk manifest: size mismatch');
    }
    return ChunkManifest(totalSize: total, chunks: List.unmodifiable(chunks));
  }
}
