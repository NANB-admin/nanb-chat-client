import 'dart:convert';

/// One piece of a chunked media object: the server media id it was uploaded
/// under, plus the length and SHA-256 of its PLAINTEXT so the receiver can
/// verify each piece (and its position) independently of the GCM tag.
class ChunkRef {
  const ChunkRef({
    required this.mediaId,
    required this.sha256,
    required this.size,
  });

  final String mediaId;

  /// SHA-256 of this chunk's plaintext.
  final List<int> sha256;

  /// Plaintext length in bytes.
  final int size;

  Map<String, dynamic> toJson() => {
        'id': mediaId,
        'sha': base64Encode(sha256),
        'n': size,
      };

  static ChunkRef fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final sha = json['sha'];
    final n = json['n'];
    if (id is! String || id.isEmpty || sha is! String || n is! int || n <= 0) {
      throw const FormatException('chunk ref: malformed entry');
    }
    final shaBytes = base64Decode(sha);
    if (shaBytes.length != 32) {
      throw const FormatException('chunk ref: sha256 must be 32 bytes');
    }
    return ChunkRef(mediaId: id, sha256: shaBytes, size: n);
  }
}
