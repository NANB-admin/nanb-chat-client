import 'dart:typed_data';
import 'dart:ui' as ui;

/// Whether [bytes] decode as an image with more than one frame. False when they
/// can't be decoded at all.
Future<bool> isAnimatedImage(List<int> bytes) async {
  try {
    final codec = await ui.instantiateImageCodec(Uint8List.fromList(bytes));
    final frames = codec.frameCount;
    codec.dispose();
    return frames > 1;
  } catch (_) {
    return false;
  }
}
