import 'dart:typed_data';

/// Not a browser: image pastes are read from the native clipboard instead.
/// Returns a no-op disposer.
void Function() listenForPastedImages(
  void Function(Uint8List bytes, String mime) onImage,
) =>
    () {};
