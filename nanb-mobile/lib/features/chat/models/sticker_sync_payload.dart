import 'dart:convert';

import 'sticker_index.dart';
import 'sticker_sync_item.dart';

/// What one of the user's devices tells the others about stickers. It rides
/// inside the encrypted message body, goes to the user's OWN devices only, and
/// is never shown as a message.
sealed class StickerSyncPayload {
  const StickerSyncPayload();

  static const _state = 'sticker_state';
  static const _data = 'sticker_data';

  String encode();

  /// The payload in [body], or null when it isn't one.
  static StickerSyncPayload? tryDecode(String body) {
    if (!body.startsWith('{') || !body.contains('"sticker_')) return null;
    final Object? raw;
    try {
      raw = jsonDecode(body);
    } on FormatException {
      return null;
    }
    if (raw is! Map) return null;
    switch (raw['_control']) {
      case _state:
        return StickerStatePayload(
          StickerIndex.fromJson(
              {'items': raw['have'], 'deleted': raw['deleted']}),
          isReply: raw['reply'] == true,
        );
      case _data:
        final items = raw['items'];
        if (items is! List) return null;
        return StickerDataPayload([
          for (final item in items) ?StickerSyncItem.fromJson(item),
        ]);
      default:
        return null;
    }
  }
}

/// "These are the stickers I have and the ones I deleted." A device that holds
/// more sends the missing ones back.
class StickerStatePayload extends StickerSyncPayload {
  const StickerStatePayload(this.index, {this.isReply = false});

  final StickerIndex index;

  /// Sent in answer to another device's state, so it isn't answered in turn.
  final bool isReply;

  @override
  String encode() => jsonEncode({
        '_control': StickerSyncPayload._state,
        'have': {for (final e in index.items.entries) e.key: e.value.toJson()},
        'deleted': index.deleted,
        if (isReply) 'reply': true,
      });
}

/// Stickers another device was missing.
class StickerDataPayload extends StickerSyncPayload {
  const StickerDataPayload(this.items);

  final List<StickerSyncItem> items;

  @override
  String encode() => jsonEncode({
        '_control': StickerSyncPayload._data,
        'items': [for (final i in items) i.toJson()],
      });
}
