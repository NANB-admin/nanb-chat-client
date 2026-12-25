/// Where the bytes of the user's stickers (and their index) are kept: files on
/// phones, an encrypted browser database on web.
abstract interface class StickerStorage {
  /// Names of everything stored.
  Future<List<String>> names();

  /// The stored bytes, or null when there is nothing under [name].
  Future<List<int>?> read(String name);

  /// Creates or replaces [name].
  Future<void> write(String name, List<int> bytes);

  /// When [name] was last written.
  Future<DateTime> modifiedAt(String name);

  Future<void> delete(String name);

  /// Removes everything.
  Future<void> clear();
}
