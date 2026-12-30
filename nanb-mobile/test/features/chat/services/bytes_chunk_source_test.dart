import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/services/bytes_chunk_source.dart';

void main() {
  test('reads the requested range', () async {
    final source = BytesChunkSource([1, 2, 3, 4, 5]);

    expect(await source.read(1, 3), [2, 3]);
  });
}
