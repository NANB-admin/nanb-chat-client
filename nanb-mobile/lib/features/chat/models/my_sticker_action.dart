/// What the user can do to one of their own stickers from its long-press menu.
enum MyStickerAction {
  /// Hear the sticker's voice clip.
  playClip,

  /// Record a voice clip for the sticker (replacing its current one).
  recordClip,

  /// Take the voice clip off the sticker.
  removeClip,

  /// Delete the sticker from My stickers.
  remove,
}
