/// A voice clip can't be attached to a sticker: it is empty, too long, or too
/// big.
class StickerClipException implements Exception {
  const StickerClipException(this.message);

  final String message;

  @override
  String toString() => message;
}
