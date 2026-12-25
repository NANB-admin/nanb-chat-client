import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/models/sticker_entry.dart';
import 'package:nanb_chat/features/chat/models/sticker_index.dart';
import 'package:nanb_chat/features/chat/models/sticker_sync_item.dart';
import 'package:nanb_chat/features/chat/models/sticker_sync_payload.dart';
import 'package:nanb_chat/features/chat/services/visible_payload.dart';

void main() {
  const name = '0123456789abcdef.png';
  const entry = StickerEntry(addedAtMs: 1, usedAtMs: 2);

  StickerStatePayload decodeState(StickerStatePayload payload) =>
      StickerSyncPayload.tryDecode(payload.encode())! as StickerStatePayload;

  test('a state keeps the stickers held', () {
    final decoded = decodeState(
        StickerStatePayload(StickerIndex(items: {name: entry})));

    expect(decoded.index.items[name]!.usedAtMs, 2);
  });

  test('a state keeps the deletions', () {
    final decoded =
        decodeState(StickerStatePayload(StickerIndex(deleted: {name: 7})));

    expect(decoded.index.deleted, {name: 7});
  });

  test('a state remembers that it is a reply', () {
    final decoded =
        decodeState(StickerStatePayload(StickerIndex(), isReply: true));

    expect(decoded.isReply, isTrue);
  });

  test('data keeps each sticker\'s upload', () {
    final decoded = StickerSyncPayload.tryDecode(const StickerDataPayload([
      StickerSyncItem(name: name, entry: entry, descriptor: 'd'),
    ]).encode())! as StickerDataPayload;

    expect(decoded.items.single.descriptor, 'd');
  });

  test('data drops an item whose name is a path', () {
    final decoded = StickerSyncPayload.tryDecode(
            '{"_control":"sticker_data","items":'
            '[{"n":"../x.png","a":1,"u":1,"m":"d"}]}')!
        as StickerDataPayload;

    expect(decoded.items, isEmpty);
  });

  test('ordinary text is not a payload', () {
    expect(StickerSyncPayload.tryDecode('send me a "sticker_'), isNull);
  });

  test('another control is not a payload', () {
    expect(
        StickerSyncPayload.tryDecode(
            '{"_control":"edit","text":"\\"sticker_"}'),
        isNull);
  });

  test('a payload is never treated as a visible message', () {
    expect(
        VisiblePayload.isVisible(
            StickerStatePayload(StickerIndex()).encode()),
        isFalse);
  });
}
