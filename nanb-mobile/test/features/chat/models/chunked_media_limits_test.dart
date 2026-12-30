import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/models/chunked_media_limits.dart';

void main() {
  const mb = 1024 * 1024;

  test('a small video is sent whole', () {
    expect(ChunkedMediaLimits.sendsChunked(20 * mb), isFalse);
  });

  test('a video over the streaming threshold is sent in pieces', () {
    expect(ChunkedMediaLimits.sendsChunked(21 * mb), isTrue);
  });

  test('a view-once video that fits one blob is sent whole', () {
    expect(ChunkedMediaLimits.sendsChunked(60 * mb, viewOnce: true), isFalse);
  });

  test('a streaming video uses small pieces', () {
    expect(ChunkedMediaLimits.chunkBytesFor(60 * mb), 4 * mb);
  });

  test('a very large file keeps the large pieces', () {
    expect(ChunkedMediaLimits.chunkBytesFor(150 * mb), 8 * mb);
  });
}
