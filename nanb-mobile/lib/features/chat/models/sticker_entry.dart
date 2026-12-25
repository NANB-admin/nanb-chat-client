/// When one of the user's stickers was added and last used, in epoch ms.
///
/// [addedAtMs] decides whether a deletion on another device removes it (a
/// sticker added again after being deleted survives). [usedAtMs] orders the
/// picker, most recent first.
class StickerEntry {
  const StickerEntry({required this.addedAtMs, required this.usedAtMs});

  final int addedAtMs;
  final int usedAtMs;

  Map<String, Object> toJson() => {'a': addedAtMs, 'u': usedAtMs};

  /// Null when [raw] isn't a well-formed entry.
  static StickerEntry? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final added = raw['a'];
    final used = raw['u'];
    if (added is! int || used is! int) return null;
    return StickerEntry(addedAtMs: added, usedAtMs: used);
  }
}
