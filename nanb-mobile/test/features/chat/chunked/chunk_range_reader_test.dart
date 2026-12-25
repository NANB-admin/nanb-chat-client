import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/models/chunk_manifest.dart';
import 'package:nanb_chat/features/chat/models/chunk_ref.dart';
import 'package:nanb_chat/features/chat/services/chunk_range_reader.dart';

final _data = List<int>.generate(25, (i) => i);
final _sizes = [10, 10, 5];

ChunkRangeReader _reader(List<int> fetched) => ChunkRangeReader(
      manifest: ChunkManifest(
        totalSize: 25,
        chunks: [
          for (final n in _sizes)
            ChunkRef(mediaId: 'm', sha256: List.filled(32, 0), size: n),
        ],
      ),
      fetchChunk: (i) async {
        fetched.add(i);
        final start = _sizes.take(i).fold<int>(0, (a, b) => a + b);
        return _data.sublist(start, start + _sizes[i]);
      },
    );

void main() {
  test('an open range is cut at the end of the first chunk it touches', () async {
    final s = await _reader([]).slice('bytes=4-');
    expect([s!.start, s.end, s.total], [4, 9, 25]);
  });

  test('the slice holds exactly the bytes of its range', () async {
    final s = await _reader([]).slice('bytes=12-14');
    expect(s!.bytes, [12, 13, 14]);
  });

  test('no Range header starts from byte 0', () async {
    final s = await _reader([]).slice(null);
    expect(s!.start, 0);
  });

  test('a range past the end has no slice', () async {
    expect(await _reader([]).slice('bytes=30-'), isNull);
  });

  test('re-reading a chunk does not fetch it twice', () async {
    final fetched = <int>[];
    final r = _reader(fetched);
    await r.slice('bytes=0-1');
    await r.slice('bytes=2-3');
    expect(fetched.where((i) => i == 0).length, 1);
  });

  test('reading a chunk prefetches the next one', () async {
    final fetched = <int>[];
    await _reader(fetched).slice('bytes=0-1');
    await Future<void>.delayed(Duration.zero);
    expect(fetched, contains(1));
  });
}
