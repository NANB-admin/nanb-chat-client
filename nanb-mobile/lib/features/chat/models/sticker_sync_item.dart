import 'sticker_entry.dart';
import 'sticker_index.dart';

/// One sticker sent to another of the user's devices: its name, its times, and
/// the descriptor of the encrypted upload that holds the image.
class StickerSyncItem {
  const StickerSyncItem({
    required this.name,
    required this.entry,
    required this.descriptor,
  });

  final String name;
  final StickerEntry entry;

  /// A `MediaDescriptor`, JSON-encoded.
  final String descriptor;

  Map<String, Object> toJson() =>
      {'n': name, ...entry.toJson(), 'm': descriptor};

  /// Null when [raw] isn't a well-formed item.
  static StickerSyncItem? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final name = raw['n'];
    final descriptor = raw['m'];
    final entry = StickerEntry.fromJson(raw);
    if (name is! String || !StickerIndex.isStickerName(name)) return null;
    if (descriptor is! String || entry == null) return null;
    return StickerSyncItem(name: name, entry: entry, descriptor: descriptor);
  }
}
