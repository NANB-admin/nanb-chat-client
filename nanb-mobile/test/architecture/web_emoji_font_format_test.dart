import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

/// The table tags listed in a TrueType file's directory.
Set<String> _tables(Uint8List font) {
  final count = ByteData.sublistView(font).getUint16(4);
  return {
    for (var i = 0; i < count; i++)
      String.fromCharCodes(font, 12 + 16 * i, 16 + 16 * i),
  };
}

void main() {
  test('the web emoji font is the vector build, not the bitmap one', () {
    // The 10.7 MB bitmap (CBDT) build crashed CanvasKit with "memory access out
    // of bounds" while registering, which froze the whole web client.
    final tables =
        _tables(File('assets/fonts/NotoColorEmoji.ttf').readAsBytesSync());

    expect(tables.contains('COLR') && !tables.contains('CBDT'), isTrue);
  });
}
