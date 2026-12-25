import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/models/chunk_manifest.dart';
import 'package:nanb_chat/features/chat/models/chunk_ref.dart';
import 'package:nanb_chat/features/chat/models/chunked_media_limits.dart';

ChunkRef _ref(String id, int size) =>
    ChunkRef(mediaId: id, sha256: List<int>.filled(32, 7), size: size);

List<int> _manifestBytes(Map<String, dynamic> body) =>
    utf8.encode('${ChunkManifest.magic}${jsonEncode(body)}');

Map<String, dynamic> _body({
  required int total,
  required List<ChunkRef> chunks,
}) =>
    {
      'v': 1,
      'total': total,
      'chunks': [for (final c in chunks) c.toJson()],
    };

void main() {
  group('ChunkManifest', () {
    test('encode then tryDecode returns the same chunks in order', () {
      final m = ChunkManifest(
        totalSize: 30,
        chunks: [_ref('a', 10), _ref('b', 10), _ref('c', 10)],
      );

      final back = ChunkManifest.tryDecode(m.encode())!;

      expect(back.chunks.map((c) => c.mediaId), ['a', 'b', 'c']);
    });

    test('encode then tryDecode preserves the total size', () {
      final m = ChunkManifest(totalSize: 20, chunks: [_ref('a', 20)]);

      expect(ChunkManifest.tryDecode(m.encode())!.totalSize, 20);
    });

    test('encode then tryDecode preserves each chunk hash', () {
      final m = ChunkManifest(totalSize: 5, chunks: [_ref('a', 5)]);

      expect(
        ChunkManifest.tryDecode(m.encode())!.chunks.single.sha256,
        List<int>.filled(32, 7),
      );
    });

    test('ordinary media is not mistaken for a manifest', () {
      expect(ChunkManifest.tryDecode(utf8.encode('just some bytes')), isNull);
    });

    test('a blob shorter than the magic prefix is not a manifest', () {
      expect(ChunkManifest.tryDecode(const [1, 2, 3]), isNull);
    });

    test('a magic-prefixed blob over the manifest size limit is ignored', () {
      final big = [
        ...utf8.encode(ChunkManifest.magic),
        ...List<int>.filled(ChunkedMediaLimits.maxManifestBytes, 65),
      ];

      expect(ChunkManifest.tryDecode(big), isNull);
    });

    test('a manifest whose chunk sizes do not add up to the total is rejected',
        () {
      final bytes = _manifestBytes(_body(total: 99, chunks: [_ref('a', 10)]));

      expect(() => ChunkManifest.tryDecode(bytes), throwsFormatException);
    });

    test('a manifest with no chunks is rejected', () {
      final bytes = _manifestBytes(_body(total: 0, chunks: const []));

      expect(() => ChunkManifest.tryDecode(bytes), throwsFormatException);
    });

    test('a manifest with too many chunks is rejected', () {
      final chunks = [
        for (var i = 0; i <= ChunkedMediaLimits.maxChunks; i++) _ref('c$i', 1),
      ];
      final bytes = _manifestBytes(_body(total: chunks.length, chunks: chunks));

      expect(() => ChunkManifest.tryDecode(bytes), throwsFormatException);
    });

    test('a manifest claiming more than the receive limit is rejected', () {
      final chunks = [
        for (var i = 0; i < 11; i++)
          _ref('c$i', ChunkedMediaLimits.maxSingleBlobBytes),
      ];
      final total = chunks.fold<int>(0, (a, c) => a + c.size);
      final bytes = _manifestBytes(_body(total: total, chunks: chunks));

      expect(() => ChunkManifest.tryDecode(bytes), throwsFormatException);
    });

    test('a magic-prefixed blob that is not JSON is rejected', () {
      final bytes = utf8.encode('${ChunkManifest.magic}not json');

      expect(() => ChunkManifest.tryDecode(bytes), throwsFormatException);
    });
  });
}
