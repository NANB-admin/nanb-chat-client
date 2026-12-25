import 'package:nanb_chat/features/chat/services/sticker_sync_service.dart';
import 'package:nanb_chat/features/chat/services/user_sticker_store.dart';

import 'memory_sticker_storage.dart';

/// One of the account's devices: its sticker store and sync service.
class StickerDevice {
  StickerDevice(this.id, this._createService);

  final String id;
  final StickerSyncService Function(StickerDevice) _createService;
  final UserStickerStore store =
      UserStickerStore(storage: MemoryStickerStorage());

  /// Chats this device can send through.
  final List<String> conversations = ['c1'];

  StickerSyncService? _service;

  StickerSyncService get service => _service ??= _createService(this);

  /// Completes when the service has no queued work.
  Future<void> get idle => _service?.idle ?? Future<void>.value();

  /// A fresh service over the same store, as after an app restart.
  StickerSyncService restart() {
    shutDown();
    return service;
  }

  void shutDown() {
    _service?.dispose();
    _service = null;
  }
}
