import 'package:flutter/services.dart';

import '../models/sticker.dart';
import 'user_sticker_store.dart';

/// Reads a sticker's encoded image bytes, from the asset bundle (bundled
/// stickers) or from [store] (user-made ones).
Future<List<int>> loadStickerBytes(
    Sticker sticker, UserStickerStore store) async {
  final asset = sticker.assetPath;
  if (asset != null) {
    final data = await rootBundle.load(asset);
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }
  final bytes = await store.read(sticker);
  if (bytes == null) throw StateError('sticker ${sticker.id} is gone');
  return bytes;
}
