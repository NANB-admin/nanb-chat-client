import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/services/media_chunk_source.dart';
import 'package:nanb_chat/features/chat/services/shared_chunk_source.dart';

class _CountingSource implements MediaChunkSource {
  int releases = 0;

  @override
  Future<int> length() async => 0;

  @override
  Future<List<int>> read(int start, int end) async => const [];

  @override
  Future<void> release() async => releases++;
}

void main() {
  test('keeps the source while another upload still needs it', () async {
    final inner = _CountingSource();
    await SharedChunkSource(inner, holders: 2).release();
    expect(inner.releases, 0);
  });

  test('releases the source once the last upload is done', () async {
    final inner = _CountingSource();
    final shared = SharedChunkSource(inner, holders: 2);
    await shared.release();
    await shared.release();
    expect(inner.releases, 1);
  });
}
