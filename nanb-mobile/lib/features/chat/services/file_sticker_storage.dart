import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'sticker_storage.dart';

/// [StickerStorage] as files in a private folder inside the app's support
/// directory. They are plaintext on disk (like any saved image), so the folder
/// is cleared on "Erase this device" / account switch.
class FileStickerStorage implements StickerStorage {
  FileStickerStorage({Future<Directory> Function()? directory})
      : _directory = directory ?? _defaultDirectory;

  final Future<Directory> Function() _directory;

  static Future<Directory> _defaultDirectory() async {
    final support = await getApplicationSupportDirectory();
    return Directory(p.join(support.path, 'stickers'));
  }

  Future<File> _file(String name) async =>
      File(p.join((await _directory()).path, name));

  @override
  Future<List<String>> names() async {
    final dir = await _directory();
    if (!await dir.exists()) return const [];
    return [
      await for (final entity in dir.list())
        if (entity is File) p.basename(entity.path),
    ];
  }

  @override
  Future<List<int>?> read(String name) async {
    final file = await _file(name);
    if (!await file.exists()) return null;
    return file.readAsBytes();
  }

  @override
  Future<void> write(String name, List<int> bytes) async {
    await (await _directory()).create(recursive: true);
    await (await _file(name)).writeAsBytes(bytes, flush: true);
  }

  @override
  Future<DateTime> modifiedAt(String name) async =>
      (await _file(name)).lastModified();

  @override
  Future<void> delete(String name) async {
    final file = await _file(name);
    if (await file.exists()) await file.delete();
  }

  @override
  Future<void> clear() async {
    final dir = await _directory();
    if (await dir.exists()) await dir.delete(recursive: true);
  }
}
