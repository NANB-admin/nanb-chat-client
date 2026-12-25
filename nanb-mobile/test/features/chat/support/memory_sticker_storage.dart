import 'package:nanb_chat/features/chat/services/sticker_storage.dart';

/// A [StickerStorage] held in memory.
class MemoryStickerStorage implements StickerStorage {
  final Map<String, List<int>> _files = {};
  final Map<String, DateTime> _modified = {};

  @override
  Future<List<String>> names() async => _files.keys.toList();

  @override
  Future<List<int>?> read(String name) async => _files[name];

  @override
  Future<void> write(String name, List<int> bytes) async {
    _files[name] = List<int>.of(bytes);
    _modified[name] = DateTime.now();
  }

  @override
  Future<DateTime> modifiedAt(String name) async => _modified[name]!;

  @override
  Future<void> delete(String name) async {
    _files.remove(name);
    _modified.remove(name);
  }

  @override
  Future<void> clear() async {
    _files.clear();
    _modified.clear();
  }
}
