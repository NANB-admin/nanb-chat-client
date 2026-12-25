/// An animated image too big to keep as a sticker. Shrinking it would flatten it
/// to a single frame, so it is refused instead.
class StickerTooLargeException implements Exception {
  const StickerTooLargeException();

  /// Wording shown to the user.
  static const message = 'That animated sticker is too big (2 MB at most).';

  @override
  String toString() => 'StickerTooLargeException';
}
