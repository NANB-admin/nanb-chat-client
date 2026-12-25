import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/models/sticker_clip.dart';
import 'package:nanb_chat/features/chat/models/sticker_image.dart';
import 'package:nanb_chat/features/chat/services/sticker_clip_codec.dart';
import 'package:nanb_chat/features/chat/services/sticker_collector.dart';
import 'package:nanb_chat/features/chat/services/sticker_normalizer.dart';
import 'package:nanb_chat/features/chat/services/user_sticker_store.dart';

import '../support/memory_sticker_storage.dart';

/// Normalizer stand-in: returns whatever the test configured, ignoring input.
class _FakeNormalizer implements StickerNormalizer {
  _FakeNormalizer(this.result);

  final StickerImage? result;

  @override
  Future<StickerImage?> normalize(List<int> bytes, String mimeType) async =>
      result;
}

void main() {
  late UserStickerStore store;

  setUp(() {
    store = UserStickerStore(storage: MemoryStickerStorage());
  });

  test('saves the normalized image, not the original bytes', () async {
    final collector = StickerCollector(
      normalizer: _FakeNormalizer(
        const StickerImage(bytes: [7, 7], mimeType: 'image/png'),
      ),
      store: store,
    );

    final saved = await collector.addFromBytes([1, 2, 3, 4, 5], 'image/jpeg');

    expect(await store.read(saved!), [7, 7]);
  });

  test('returns null for an image that cannot be decoded', () async {
    final collector = StickerCollector(
      normalizer: _FakeNormalizer(null),
      store: store,
    );

    expect(await collector.addFromBytes([1], 'image/png'), isNull);
  });

  test('saves nothing for an image that cannot be decoded', () async {
    final collector = StickerCollector(
      normalizer: _FakeNormalizer(null),
      store: store,
    );

    await collector.addFromBytes([1], 'image/png');

    expect(await store.list(), isEmpty);
  });
  group('with a voice clip', () {
    const clip = StickerClip(bytes: [4, 4, 4], durationMs: 1500);
    StickerCollector collector() => StickerCollector(
          normalizer: _FakeNormalizer(
            const StickerImage(bytes: [7, 7], mimeType: 'image/png'),
          ),
          store: store,
        );

    test('keeps the clip on the saved sticker', () async {
      final saved = await collector().addFromBytes([1], 'image/png', clip: clip);

      final parts = StickerClipCodec.unpack((await store.read(saved!))!);
      expect(parts.clip!.bytes, [4, 4, 4]);
    });

    test('keeps the normalized image under the clip', () async {
      final saved = await collector().addFromBytes([1], 'image/png', clip: clip);

      final parts = StickerClipCodec.unpack((await store.read(saved!))!);
      expect(parts.image, [7, 7]);
    });

    test('saves the sticker without a clip the sticker cannot carry',
        () async {
      final huge = StickerClip(
          bytes: List<int>.filled(StickerClipCodec.maxClipBytes + 1, 1),
          durationMs: 1000);

      final saved =
          await collector().addFromBytes([1], 'image/png', clip: huge);

      expect(await store.read(saved!), [7, 7]);
    });
  });
}
