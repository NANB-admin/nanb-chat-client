import 'package:nanb_chat/features/chat/services/sticker_storage.dart';

/// A [StickerStorage] that can't be opened.
class UnavailableStickerStorage implements StickerStorage {
  static Never _fail() => throw UnsupportedError('no sticker storage');

  @override
  Future<List<String>> names() async => _fail();

  @override
  Future<List<int>?> read(String name) async => _fail();

  @override
  Future<void> write(String name, List<int> bytes) async => _fail();

  @override
  Future<DateTime> modifiedAt(String name) async => _fail();

  @override
  Future<void> delete(String name) async => _fail();

  @override
  Future<void> clear() async => _fail();
}
