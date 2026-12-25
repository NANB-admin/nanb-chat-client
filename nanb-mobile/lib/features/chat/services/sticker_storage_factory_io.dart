import 'file_sticker_storage.dart';
import 'sticker_storage.dart';

/// Phones and desktop: stickers are files in the app's support directory.
StickerStorage createStickerStorage() => FileStickerStorage();
