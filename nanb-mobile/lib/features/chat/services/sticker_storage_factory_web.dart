import '../../../core/db/web/indexed_db_web_db_store.dart';
import 'db_sticker_storage.dart';
import 'sticker_storage.dart';

/// Browser: stickers live in their own encrypted IndexedDB database.
StickerStorage createStickerStorage() => DbStickerStorage(
    IndexedDbWebDbStore(databaseName: 'nanb_chat_stickers'));
