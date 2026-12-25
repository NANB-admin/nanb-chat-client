import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/models/sticker_clip.dart';
import 'package:nanb_chat/features/chat/models/sticker_clip_exception.dart';
import 'package:nanb_chat/features/chat/services/sticker_clip_codec.dart';

void main() {
  // A tiny but valid PNG signature + IEND, standing in for an image.
  final image = <int>[
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
    0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
  ];
  final clip = StickerClip(bytes: List<int>.generate(300, (i) => i % 251), durationMs: 2500);

  group('pack + unpack', () {
    test('returns the original image bytes', () {
      final parts = StickerClipCodec.unpack(StickerClipCodec.pack(image, clip));
      expect(parts.image, image);
    });

    test('returns the original clip bytes', () {
      final parts = StickerClipCodec.unpack(StickerClipCodec.pack(image, clip));
      expect(parts.clip!.bytes, clip.bytes);
    });

    test('returns the original clip duration', () {
      final parts = StickerClipCodec.unpack(StickerClipCodec.pack(image, clip));
      expect(parts.clip!.durationMs, 2500);
    });

    test('keeps the image bytes as the start of the packed bytes', () {
      final packed = StickerClipCodec.pack(image, clip);
      expect(packed.sublist(0, image.length), image);
    });

    test('replaces the clip when the image already carries one', () {
      final first = StickerClipCodec.pack(image, clip);
      final other = StickerClip(bytes: [1, 2, 3], durationMs: 900);
      final parts = StickerClipCodec.unpack(StickerClipCodec.pack(first, other));
      expect(parts.clip!.bytes, [1, 2, 3]);
      expect(parts.image, image);
    });
  });

  group('unpack', () {
    test('finds no clip in a plain image', () {
      expect(StickerClipCodec.unpack(image).clip, isNull);
    });

    test('returns a plain image unchanged', () {
      expect(StickerClipCodec.unpack(image).image, image);
    });

    test('finds no clip in empty bytes', () {
      expect(StickerClipCodec.unpack(const <int>[]).clip, isNull);
    });

    test('ignores a trailer whose clip length exceeds the bytes', () {
      final packed = StickerClipCodec.pack(image, clip);
      final bytes = Uint8List.fromList(packed);
      ByteData.sublistView(bytes, bytes.length - 16, bytes.length - 12)
          .setUint32(0, 999999, Endian.little);
      expect(StickerClipCodec.unpack(bytes).clip, isNull);
    });

    test('ignores a trailer that leaves no image', () {
      final bytes = Uint8List(16 + 4);
      bytes.setRange(bytes.length - 8, bytes.length, 'NANBCLP1'.codeUnits);
      ByteData.sublistView(bytes, 4, 8).setUint32(0, 4, Endian.little);
      ByteData.sublistView(bytes, 8, 12).setUint32(0, 1000, Endian.little);
      expect(StickerClipCodec.unpack(bytes).clip, isNull);
    });

    test('ignores bytes that merely end with a similar marker', () {
      final bytes = [...image, ...'NANBCLP2'.codeUnits];
      expect(StickerClipCodec.unpack(bytes).clip, isNull);
    });
  });

  group('pack limits', () {
    test('rejects an empty clip', () {
      expect(
        () => StickerClipCodec.pack(image, const StickerClip(bytes: [], durationMs: 1000)),
        throwsA(isA<StickerClipException>()),
      );
    });

    test('rejects a clip longer than the maximum', () {
      final tooLong = StickerClip(
          bytes: clip.bytes, durationMs: StickerClipCodec.maxDurationMs + 1);
      expect(() => StickerClipCodec.pack(image, tooLong),
          throwsA(isA<StickerClipException>()));
    });

    test('rejects a clip with no duration', () {
      final none = StickerClip(bytes: clip.bytes, durationMs: 0);
      expect(() => StickerClipCodec.pack(image, none),
          throwsA(isA<StickerClipException>()));
    });

    test('rejects a clip over the size limit', () {
      final big = StickerClip(
          bytes: List<int>.filled(StickerClipCodec.maxClipBytes + 1, 7),
          durationMs: 1000);
      expect(() => StickerClipCodec.pack(image, big),
          throwsA(isA<StickerClipException>()));
    });
  });

  group('StickerClip', () {
    test('recognises WAV bytes', () {
      final wav = StickerClip(
          bytes: [...'RIFF'.codeUnits, 0, 0, 0, 0, ...'WAVE'.codeUnits, 1],
          durationMs: 1000);
      expect(wav.isWav, isTrue);
      expect(wav.mimeType, 'audio/wav');
      expect(wav.fileExtension, 'wav');
    });

    test('treats other audio as MP4', () {
      expect(clip.isWav, isFalse);
      expect(clip.mimeType, 'audio/mp4');
      expect(clip.fileExtension, 'm4a');
    });
  });
}
