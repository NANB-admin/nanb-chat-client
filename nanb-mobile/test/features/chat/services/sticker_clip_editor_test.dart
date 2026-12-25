import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/models/sticker.dart';
import 'package:nanb_chat/features/chat/models/sticker_clip.dart';
import 'package:nanb_chat/features/chat/models/sticker_clip_exception.dart';
import 'package:nanb_chat/features/chat/models/sticker_image.dart';
import 'package:nanb_chat/features/chat/services/sticker_clip_codec.dart';
import 'package:nanb_chat/features/chat/services/sticker_clip_editor.dart';
import 'package:nanb_chat/features/chat/services/user_sticker_store.dart';

import '../support/memory_sticker_storage.dart';

void main() {
  late UserStickerStore store;
  late StickerClipEditor editor;
  late Sticker sticker;

  const image = StickerImage(bytes: [1, 2, 3, 4, 5, 6], mimeType: 'image/png');
  const clip = StickerClip(bytes: [7, 7, 7, 7], durationMs: 2000);

  setUp(() async {
    store = UserStickerStore(storage: MemoryStickerStorage());
    editor = StickerClipEditor(store);
    sticker = await store.add(image);
  });

  test('a copy saved with a clip carries that clip', () async {
    final copy = await editor.saveCopyWithClip(
        const StickerImage(bytes: [9, 8, 7, 6, 5], mimeType: 'image/png'),
        clip);

    expect((await editor.clipOf(copy))!.bytes, clip.bytes);
  });

  test('a copy saved with a clip leaves the other stickers alone', () async {
    await editor.saveCopyWithClip(
        const StickerImage(bytes: [9, 8, 7, 6, 5], mimeType: 'image/png'),
        clip);

    expect(await store.list(), hasLength(2));
  });

  test('a sticker starts with no clip', () async {
    expect(await editor.clipOf(sticker), isNull);
  });

  test('attach returns a different sticker', () async {
    final withClip = await editor.attach(sticker, clip);

    expect(withClip, isNot(sticker));
  });

  test('the sticker with a clip carries that clip', () async {
    final withClip = await editor.attach(sticker, clip);

    final found = await editor.clipOf(withClip!);
    expect(found!.bytes, clip.bytes);
    expect(found.durationMs, 2000);
  });

  test('attach keeps the image bytes', () async {
    final withClip = await editor.attach(sticker, clip);

    final bytes = await store.read(withClip!);
    expect(StickerClipCodec.unpack(bytes!).image, image.bytes);
  });

  test('attach removes the sticker it replaces', () async {
    final withClip = await editor.attach(sticker, clip);

    expect(await store.list(), [withClip]);
  });

  test('attach keeps the sticker the same MIME type', () async {
    final withClip = await editor.attach(sticker, clip);

    expect(withClip!.mimeType, 'image/png');
  });

  test('attaching the clip it already has keeps the sticker', () async {
    final withClip = await editor.attach(sticker, clip);

    final again = await editor.attach(withClip!, clip);

    expect(again, withClip);
    expect(await store.list(), [withClip]);
  });

  test('attaching another clip replaces the first', () async {
    final withClip = await editor.attach(sticker, clip);
    const second = StickerClip(bytes: [8, 8], durationMs: 1000);

    final replaced = await editor.attach(withClip!, second);

    expect((await editor.clipOf(replaced!))!.bytes, [8, 8]);
    expect(await store.list(), [replaced]);
  });

  test('detach restores the original sticker', () async {
    final withClip = await editor.attach(sticker, clip);

    final plain = await editor.detach(withClip!);

    expect(plain, sticker);
    expect(await store.list(), [sticker]);
  });

  test('detach leaves a sticker without a clip alone', () async {
    expect(await editor.detach(sticker), sticker);
  });

  test('attach returns null for a sticker that is gone', () async {
    await store.remove(sticker);

    expect(await editor.attach(sticker, clip), isNull);
  });

  test('detach returns null for a sticker that is gone', () async {
    await store.remove(sticker);

    expect(await editor.detach(sticker), isNull);
  });

  test('an invalid clip leaves the sticker untouched', () async {
    const empty = StickerClip(bytes: [], durationMs: 1000);

    await expectLater(
        editor.attach(sticker, empty), throwsA(isA<StickerClipException>()));
    expect(await store.list(), [sticker]);
  });

  test('announces the new and the removed sticker as edits', () async {
    final edits = <Sticker>[];
    final sub = store.edits.listen(edits.add);

    final withClip = await editor.attach(sticker, clip);
    await Future<void>.delayed(Duration.zero);
    await sub.cancel();

    expect(edits, [withClip, sticker]);
  });
}
