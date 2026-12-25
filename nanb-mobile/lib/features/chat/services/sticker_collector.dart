import '../models/sticker.dart';
import '../models/sticker_clip.dart';
import '../models/sticker_clip_exception.dart';
import '../models/sticker_image.dart';
import 'sticker_clip_codec.dart';
import 'sticker_normalizer.dart';
import 'user_sticker_store.dart';

/// Saves an image as one of the user's stickers: normalizes it (size/format) and
/// hands it to the [UserStickerStore]. Shared by the "Add to stickers" message
/// action and the picker's "+" button so both behave identically.
class StickerCollector {
  StickerCollector({
    required StickerNormalizer normalizer,
    required UserStickerStore store,
  })  : _normalizer = normalizer,
        _store = store;

  final StickerNormalizer _normalizer;
  final UserStickerStore _store;

  /// Returns the saved sticker, or null when [bytes] isn't a decodable image.
  /// A [clip] (the voice clip a received sticker carried) stays attached.
  Future<Sticker?> addFromBytes(
    List<int> bytes,
    String mimeType, {
    StickerClip? clip,
  }) async {
    final image = await _normalizer.normalize(bytes, mimeType);
    if (image == null) return null;
    if (clip == null) return _store.add(image);
    try {
      return await _store.add(StickerImage(
        bytes: StickerClipCodec.pack(image.bytes, clip),
        mimeType: image.mimeType,
      ));
    } on StickerClipException {
      // A clip the sticker can't carry (too big) costs the clip, not the sticker.
      return _store.add(image);
    }
  }
}
