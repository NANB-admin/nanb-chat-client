import 'dart:typed_data';

import '../models/sticker_clip.dart';
import '../models/sticker_clip_exception.dart';
import '../models/sticker_parts.dart';

/// Attaches a voice clip to a sticker's image bytes, and takes it off again.
///
/// The clip goes AFTER the image, followed by a 16-byte trailer:
/// `clip | clipLength u32 | durationMs u32 | "NANBCLP1"` (little-endian).
/// PNG, JPEG, GIF and WebP decoders all stop at the end of the image, so a
/// client that doesn't know about clips still shows the plain sticker, and the
/// sticker stays ONE encrypted upload — nothing in the wire format, the
/// database or the server changes. It also means a saved sticker, a synced
/// sticker and a sent sticker are the same bytes.
class StickerClipCodec {
  const StickerClipCodec._();

  /// Longest clip that can be attached: what the recorder allows, plus some
  /// slack for the recorder's tail.
  static const maxDurationMs = 8000;

  /// Largest clip: 8 s of 16-bit 16 kHz mono WAV is about 256 KB.
  static const maxClipBytes = 300 * 1024;

  static const _magic = 'NANBCLP1';
  static const _trailerLength = 16;

  /// [image] with [clip] attached, replacing any clip it already carries.
  static List<int> pack(List<int> image, StickerClip clip) {
    if (clip.bytes.isEmpty) {
      throw const StickerClipException('The voice clip is empty.');
    }
    if (clip.durationMs <= 0 || clip.durationMs > maxDurationMs) {
      throw const StickerClipException('The voice clip is too long.');
    }
    if (clip.bytes.length > maxClipBytes) {
      throw const StickerClipException('The voice clip is too big.');
    }
    final plain = unpack(image).image;
    final out = BytesBuilder(copy: false)
      ..add(plain)
      ..add(clip.bytes);
    final trailer = ByteData(_trailerLength - _magic.length)
      ..setUint32(0, clip.bytes.length, Endian.little)
      ..setUint32(4, clip.durationMs, Endian.little);
    out
      ..add(trailer.buffer.asUint8List())
      ..add(_magic.codeUnits);
    return out.takeBytes();
  }

  /// [bytes] split into the image and its clip. A sticker with no (or a
  /// damaged) trailer comes back whole, with no clip.
  static StickerParts unpack(List<int> bytes) {
    final plain = StickerParts(image: bytes);
    final end = bytes.length;
    if (end <= _trailerLength) return plain;
    final magicAt = end - _magic.length;
    for (var i = 0; i < _magic.length; i++) {
      if (bytes[magicAt + i] != _magic.codeUnitAt(i)) return plain;
    }
    final lengths = Uint8List.fromList(
        bytes.sublist(end - _trailerLength, end - _magic.length));
    final view = ByteData.sublistView(lengths);
    final clipLength = view.getUint32(0, Endian.little);
    final durationMs = view.getUint32(4, Endian.little);
    final imageLength = end - _trailerLength - clipLength;
    if (clipLength == 0 || imageLength <= 0) return plain;
    if (durationMs == 0 || durationMs > maxDurationMs) return plain;
    return StickerParts(
      image: bytes.sublist(0, imageLength),
      clip: StickerClip(
        bytes: bytes.sublist(imageLength, imageLength + clipLength),
        durationMs: durationMs,
      ),
    );
  }
}
