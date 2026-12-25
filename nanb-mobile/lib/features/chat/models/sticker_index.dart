import 'dart:convert';

import 'sticker_entry.dart';

/// Bookkeeping for the user's stickers: the ones held, by storage name, and the
/// ones deleted (name -> when, epoch ms) so a device that still has an old copy
/// can't bring a deleted sticker back.
class StickerIndex {
  StickerIndex({Map<String, StickerEntry>? items, Map<String, int>? deleted})
      : items = items ?? {},
        deleted = deleted ?? {};

  final Map<String, StickerEntry> items;
  final Map<String, int> deleted;

  /// A sticker's storage name: 16 hex chars of its content hash plus an image
  /// extension. Anything else (including a path) is never written to storage.
  static final RegExp _name = RegExp(r'^[0-9a-f]{16}\.(png|webp|gif|jpg)$');

  static bool isStickerName(String name) => _name.hasMatch(name);

  Map<String, Object> toJson() => {
        'items': {for (final e in items.entries) e.key: e.value.toJson()},
        'deleted': deleted,
      };

  String encode() => jsonEncode(toJson());

  /// Reads the `items` / `deleted` maps of [raw], skipping anything malformed.
  static StickerIndex fromJson(Object? raw) {
    final index = StickerIndex();
    if (raw is! Map) return index;
    final items = raw['items'];
    if (items is Map) {
      items.forEach((name, value) {
        final entry = StickerEntry.fromJson(value);
        if (name is String && isStickerName(name) && entry != null) {
          index.items[name] = entry;
        }
      });
    }
    final deleted = raw['deleted'];
    if (deleted is Map) {
      deleted.forEach((name, at) {
        if (name is String && isStickerName(name) && at is int) {
          index.deleted[name] = at;
        }
      });
    }
    return index;
  }
}
