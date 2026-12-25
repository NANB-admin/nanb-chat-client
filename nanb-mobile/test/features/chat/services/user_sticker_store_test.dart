import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/models/sticker.dart';
import 'package:nanb_chat/features/chat/models/sticker_entry.dart';
import 'package:nanb_chat/features/chat/models/sticker_image.dart';
import 'package:nanb_chat/features/chat/models/sticker_index.dart';
import 'package:nanb_chat/features/chat/services/user_sticker_store.dart';

import '../support/memory_sticker_storage.dart';

void main() {
  late MemoryStickerStorage storage;
  late DateTime now;
  late UserStickerStore store;

  setUp(() {
    storage = MemoryStickerStorage();
    now = DateTime.utc(2026, 1, 1);
    store = UserStickerStore(storage: storage, now: () => now);
  });

  const png = StickerImage(bytes: [1, 2, 3], mimeType: 'image/png');
  const other = StickerImage(bytes: [9, 9, 9], mimeType: 'image/png');
  const received = StickerEntry(addedAtMs: 5, usedAtMs: 5);

  int ms() => now.millisecondsSinceEpoch;

  void advance() => now = now.add(const Duration(minutes: 1));

  test('lists nothing before any sticker is added', () async {
    expect(await store.list(), isEmpty);
  });

  test('an added sticker appears in the list', () async {
    final added = await store.add(png);

    expect(await store.list(), [added]);
  });

  test('stores the exact bytes it was given', () async {
    final added = await store.add(png);

    expect(await store.read(added), [1, 2, 3]);
  });

  test('names the sticker with an extension matching the mime type', () async {
    final added = await store.add(
      const StickerImage(bytes: [1], mimeType: 'image/webp'),
    );

    expect(added.userName, endsWith('.webp'));
  });

  test('gives the same image the same name on another device', () async {
    final elsewhere = UserStickerStore(storage: MemoryStickerStorage());

    expect(await elsewhere.add(png), await store.add(png));
  });

  test('adding the same image twice keeps a single sticker', () async {
    await store.add(png);
    await store.add(png);

    expect((await store.list()).length, 1);
  });

  test('lists the most recently added sticker first', () async {
    final first = await store.add(png);
    advance();
    final second = await store.add(other);

    expect(await store.list(), [second, first]);
  });

  test('re-adding an existing sticker moves it to the front', () async {
    final first = await store.add(png);
    advance();
    await store.add(other);
    advance();

    await store.add(png);

    expect((await store.list()).first, first);
  });

  test('using a sticker moves it to the front', () async {
    final first = await store.add(png);
    advance();
    await store.add(other);

    await store.markUsed(first);

    expect((await store.list()).first, first);
  });

  test('keeps the used order across a restart', () async {
    final first = await store.add(png);
    advance();
    await store.add(other);
    await store.markUsed(first);

    final reopened = UserStickerStore(storage: storage);

    expect((await reopened.list()).first, first);
  });

  test('using a sticker is not announced as an edit', () async {
    final first = await store.add(png);
    await pumpEventQueue();
    final edits = <Sticker>[];
    store.edits.listen(edits.add);

    await store.markUsed(first);
    await pumpEventQueue();

    expect(edits, isEmpty);
  });

  test('lists a sticker saved before there was an index', () async {
    await storage.write('0123456789abcdef.png', [4]);

    expect(await store.list(), [const Sticker.user('0123456789abcdef.png')]);
  });

  test('rebuilds the list when the index is damaged', () async {
    final added = await store.add(png);
    await storage.write('_index.json', utf8.encode('{not json'));

    expect(await store.list(), [added]);
  });

  test('remove deletes the sticker', () async {
    final added = await store.add(png);

    await store.remove(added);

    expect(await store.list(), isEmpty);
  });

  test('remove records when the sticker was deleted', () async {
    final added = await store.add(png);
    advance();

    await store.remove(added);

    expect((await store.snapshot()).deleted, {added.id: ms()});
  });

  test('announces an added sticker', () async {
    final edits = <Sticker>[];
    store.edits.listen(edits.add);

    final added = await store.add(png);
    await pumpEventQueue();

    expect(edits, [added]);
  });

  test('announces a removed sticker', () async {
    final added = await store.add(png);
    await pumpEventQueue();
    final edits = <Sticker>[];
    store.edits.listen(edits.add);

    await store.remove(added);
    await pumpEventQueue();

    expect(edits, [added]);
  });

  test('adding a deleted sticker again outdates the deletion', () async {
    final added = await store.add(png);
    await store.remove(added);
    final deletedAt = (await store.snapshot()).deleted[added.id]!;

    await store.add(png);

    expect((await store.snapshot()).items[added.id]!.addedAtMs,
        greaterThan(deletedAt));
  });

  test('applies a deletion made after the sticker was added', () async {
    final added = await store.add(png);

    await store
        .applyRemoteState(StickerIndex(deleted: {added.id: ms() + 1000}));

    expect(await store.list(), isEmpty);
  });

  test('ignores a deletion made before the sticker was added', () async {
    final added = await store.add(png);

    await store
        .applyRemoteState(StickerIndex(deleted: {added.id: ms() - 1000}));

    expect(await store.list(), [added]);
  });

  test('adopts a later use time from another device', () async {
    final first = await store.add(png);
    advance();
    await store.add(other);

    await store.applyRemoteState(StickerIndex(items: {
      first.id: StickerEntry(addedAtMs: 0, usedAtMs: ms() + 1000),
    }));

    expect((await store.list()).first, first);
  });

  test('saves a sticker another device sent', () async {
    final name = await UserStickerStore.nameFor(png.bytes, png.mimeType);

    await store.applyRemoteSticker(name, png.bytes, received);

    expect(await store.list(), [Sticker.user(name)]);
  });

  test('refuses a received sticker whose bytes do not match its name',
      () async {
    final name = await UserStickerStore.nameFor(png.bytes, png.mimeType);

    final saved =
        await store.applyRemoteSticker(name, other.bytes, received);

    expect(saved, isFalse);
  });

  test('refuses a received sticker whose name is a path', () async {
    final saved = await store.applyRemoteSticker(
        '../escape.png', png.bytes, received);

    expect(saved, isFalse);
  });

  test('refuses a received sticker deleted here after it was added', () async {
    final added = await store.add(png);
    await store.remove(added);

    final saved =
        await store.applyRemoteSticker(added.id, png.bytes, received);

    expect(saved, isFalse);
  });

  test('a received sticker is not announced as an edit', () async {
    final name = await UserStickerStore.nameFor(png.bytes, png.mimeType);
    final edits = <Sticker>[];
    store.edits.listen(edits.add);

    await store.applyRemoteSticker(name, png.bytes, received);
    await pumpEventQueue();

    expect(edits, isEmpty);
  });

  test('signals a change when a sticker is added', () async {
    final before = store.changes.value;

    await store.add(png);

    expect(store.changes.value, greaterThan(before));
  });

  test('clear deletes every sticker', () async {
    await store.add(png);
    await store.add(other);

    await store.clear();

    expect(await store.list(), isEmpty);
  });

  test('clear forgets deletions', () async {
    await store.remove(await store.add(png));

    await store.clear();

    expect((await store.snapshot()).deleted, isEmpty);
  });

  test('clear is a no-op when nothing was ever saved', () async {
    await store.clear();

    expect(await store.list(), isEmpty);
  });
}
