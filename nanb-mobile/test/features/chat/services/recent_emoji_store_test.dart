import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/secure_storage/secure_storage.dart';
import 'package:nanb_chat/features/chat/services/recent_emoji_store.dart';

void main() {
  late SecureStorageInMemory storage;
  late RecentEmojiStore store;

  setUp(() {
    storage = SecureStorageInMemory();
    store = RecentEmojiStore(storage: storage);
  });

  test('starts empty', () async {
    expect(await store.load(), isEmpty);
  });

  test('lists the latest pick first', () async {
    await store.record('a');
    await store.record('b');

    expect(await store.load(), ['b', 'a']);
  });

  test('picking again moves the emoji to the front without repeating it',
      () async {
    await store.record('a');
    await store.record('b');
    await store.record('a');

    expect(await store.load(), ['a', 'b']);
  });

  test('keeps only the newest entries', () async {
    for (var i = 0; i < RecentEmojiStore.limit + 3; i++) {
      await store.record('$i');
    }

    expect(await store.load(), hasLength(RecentEmojiStore.limit));
  });

  test('persists across store instances', () async {
    await store.record('a');

    expect(await RecentEmojiStore(storage: storage).load(), ['a']);
  });

  test('unreadable stored data loads as empty', () async {
    await storage.putString(RecentEmojiStore.storageKey, 'not json');

    expect(await store.load(), isEmpty);
  });
}
