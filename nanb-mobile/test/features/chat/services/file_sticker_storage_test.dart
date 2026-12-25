import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/services/file_sticker_storage.dart';

void main() {
  late Directory root;
  late FileStickerStorage storage;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('sticker_files_test');
    // A subfolder that doesn't exist yet, as on a fresh install.
    storage = FileStickerStorage(
      directory: () async => Directory('${root.path}/stickers'),
    );
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('holds nothing before the first write', () async {
    expect(await storage.names(), isEmpty);
  });

  test('reads back the bytes it wrote', () async {
    await storage.write('a.png', [1, 2]);

    expect(await storage.read('a.png'), [1, 2]);
  });

  test('lists what it wrote', () async {
    await storage.write('a.png', [1]);

    expect(await storage.names(), ['a.png']);
  });

  test('reads null for something it does not hold', () async {
    expect(await storage.read('missing.png'), isNull);
  });

  test('delete removes the entry', () async {
    await storage.write('a.png', [1]);

    await storage.delete('a.png');

    expect(await storage.names(), isEmpty);
  });

  test('clear removes everything', () async {
    await storage.write('a.png', [1]);

    await storage.clear();

    expect(await storage.names(), isEmpty);
  });
}
