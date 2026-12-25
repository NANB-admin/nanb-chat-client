import 'dart:typed_data';

import 'package:pasteboard/pasteboard.dart';

/// The image currently on the clipboard (PNG/JPEG bytes), or null when the
/// clipboard holds no image. Never throws.
Future<Uint8List?> readClipboardImage() async {
  try {
    final bytes = await Pasteboard.image;
    if (bytes == null || bytes.isEmpty) return null;
    return bytes;
  } catch (_) {
    return null;
  }
}
