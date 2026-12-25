import 'dart:typed_data';

/// A two-frame GIF with a [width]x[height] canvas, padded with comment blocks
/// to at least [minBytes].
Uint8List animatedGif({int width = 1, int height = 1, int minBytes = 0}) {
  const frame = <int>[
    0x21, 0xF9, 0x04, 0x00, 0x0A, 0x00, 0x00, 0x00, // 100 ms delay
    0x2C, 0, 0, 0, 0, 1, 0, 1, 0, 0x00, // 1x1 image
    0x02, 0x02, 0x44, 0x01, 0x00, // pixel data
  ];
  final bytes = <int>[
    ...'GIF89a'.codeUnits,
    width & 0xFF, width >> 8, height & 0xFF, height >> 8,
    0x80, 0x00, 0x00, // two-colour palette
    0x00, 0x00, 0x00, 0xFF, 0xFF, 0xFF,
    ...frame,
    ...frame,
  ];
  if (bytes.length < minBytes) {
    bytes.addAll(const [0x21, 0xFE]);
    while (bytes.length < minBytes) {
      bytes
        ..add(0xFF)
        ..addAll(List<int>.filled(0xFF, 0x20));
    }
    bytes.add(0x00);
  }
  bytes.add(0x3B);
  return Uint8List.fromList(bytes);
}
