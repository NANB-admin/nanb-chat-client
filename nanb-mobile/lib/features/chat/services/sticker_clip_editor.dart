import '../models/sticker.dart';
import '../models/sticker_clip.dart';
import '../models/sticker_image.dart';
import 'sticker_clip_codec.dart';
import 'user_sticker_store.dart';

/// Adds, replaces and removes the voice clip on one of the user's stickers.
///
/// A sticker's name is a hash of its bytes, and the clip is part of those
/// bytes, so changing the clip makes a NEW sticker and removes the old one.
/// Both go through the store's normal add / remove, which is what shares them
/// with the user's other devices — no sync change is needed.
class StickerClipEditor {
  StickerClipEditor(this._store);

  final UserStickerStore _store;

  /// The clip on [sticker], or null when it has none (or is gone).
  Future<StickerClip?> clipOf(Sticker sticker) async {
    final bytes = await _store.read(sticker);
    if (bytes == null) return null;
    return StickerClipCodec.unpack(bytes).clip;
  }

  /// [sticker] with [clip] attached, replacing any clip it had. Returns the
  /// resulting sticker (a different one from [sticker]), or null when
  /// [sticker] is gone. Throws a `StickerClipException` for a clip that is
  /// empty, too long or too big.
  Future<Sticker?> attach(Sticker sticker, StickerClip clip) async {
    final bytes = await _store.read(sticker);
    if (bytes == null) return null;
    return _replace(sticker, StickerClipCodec.pack(bytes, clip));
  }

  /// [sticker] without its clip. Returns the resulting sticker, [sticker]
  /// itself when it had no clip, or null when it is gone.
  Future<Sticker?> detach(Sticker sticker) async {
    final bytes = await _store.read(sticker);
    if (bytes == null) return null;
    final parts = StickerClipCodec.unpack(bytes);
    if (!parts.hasClip) return sticker;
    return _replace(sticker, parts.image);
  }

  /// A new sticker in My stickers made from [image] (a bundled sticker's
  /// bytes) with [clip] attached. Bundled stickers can't carry a clip
  /// themselves, so the user gets their own copy.
  Future<Sticker> saveCopyWithClip(StickerImage image, StickerClip clip) {
    return _store.add(StickerImage(
      bytes: StickerClipCodec.pack(image.bytes, clip),
      mimeType: image.mimeType,
    ));
  }

  Future<Sticker> _replace(Sticker old, List<int> bytes) async {
    // Added before the old one is removed, so a failure never loses a sticker.
    final added =
        await _store.add(StickerImage(bytes: bytes, mimeType: old.mimeType));
    if (added != old) await _store.remove(old);
    return added;
  }
}
