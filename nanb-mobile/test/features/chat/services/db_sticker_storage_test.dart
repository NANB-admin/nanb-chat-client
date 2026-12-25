import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/db/web/in_memory_web_db_store.dart';
import 'package:nanb_chat/features/chat/services/db_sticker_storage.dart';

void main() {
  late InMemoryWebDbStore db;
  late DbStickerStorage storage;

  setUp(() {
    db = InMemoryWebDbStore();
    storage = DbStickerStorage(db);
  });

  test('reads back the bytes it wrote', () async {
    await storage.write('a.png', [1, 2]);

    expect(await storage.read('a.png'), [1, 2]);
  });

  test('keeps entries across a reload', () async {
    await storage.write('a.png', [1, 2]);

    expect(await DbStickerStorage(db).read('a.png'), [1, 2]);
  });

  test('remembers when an entry was written', () async {
    final at = DateTime(2026, 3, 4, 5, 6);
    await DbStickerStorage(db, now: () => at).write('a.png', [1]);

    expect(await DbStickerStorage(db).modifiedAt('a.png'), at);
  });

  test('delete removes the entry for good', () async {
    await storage.write('a.png', [1]);

    await storage.delete('a.png');

    expect(await DbStickerStorage(db).names(), isEmpty);
  });

  test('clear removes everything', () async {
    await storage.write('a.png', [1]);

    await storage.clear();

    expect(await storage.names(), isEmpty);
  });

  test('a failed write is not kept in memory', () async {
    await storage.names();
    db.failWritesWith = StateError('disk full');

    await storage.write('a.png', [1]).catchError((Object _) {});

    expect(await storage.names(), isEmpty);
  });
}
