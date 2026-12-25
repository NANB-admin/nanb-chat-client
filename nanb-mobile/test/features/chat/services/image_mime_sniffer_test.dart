import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/services/image_mime_sniffer.dart';

void main() {
  test('recognises PNG', () {
    expect(sniffImageMime(Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0])),
        'image/png');
  });

  test('recognises JPEG', () {
    expect(sniffImageMime(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0])),
        'image/jpeg');
  });

  test('recognises GIF', () {
    expect(sniffImageMime(Uint8List.fromList([0x47, 0x49, 0x46, 0x38, 0x39])),
        'image/gif');
  });

  test('recognises WebP', () {
    final b = Uint8List.fromList(
        [0x52, 0x49, 0x46, 0x46, 0, 0, 0, 0, 0x57, 0x45, 0x42, 0x50]);
    expect(sniffImageMime(b), 'image/webp');
  });

  test('rejects non-images', () {
    expect(sniffImageMime(Uint8List.fromList([1, 2, 3])), isNull);
  });

  test('rejects empty input', () {
    expect(sniffImageMime(Uint8List(0)), isNull);
  });
}
