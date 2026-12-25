import 'sticker_clip.dart';

/// A sticker's bytes taken apart: the image, and the voice clip attached to it
/// (null when it has none).
class StickerParts {
  const StickerParts({required this.image, this.clip});

  final List<int> image;
  final StickerClip? clip;

  bool get hasClip => clip != null;
}
