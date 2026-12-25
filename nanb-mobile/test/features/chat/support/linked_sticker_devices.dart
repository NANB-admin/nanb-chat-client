import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/models/sticker_sync_payload.dart';
import 'package:nanb_chat/features/chat/services/sticker_sync_service.dart';

import 'sticker_device.dart';

/// Devices wired to each other in memory: messages are delivered straight to
/// the other devices' services, and uploads are kept in a map.
class LinkedStickerDevices {
  final Map<String, StickerDevice> _devices = {};
  final Map<String, List<int>> _uploaded = {};

  /// Every message body sent.
  final List<String> sent = [];

  /// While true, nothing sent arrives.
  bool dropMessages = false;

  /// While true, sticker data is sent but never arrives.
  bool dropData = false;

  int get uploads => _uploaded.length;

  int get dataMessages => sent
      .where((b) => StickerSyncPayload.tryDecode(b) is StickerDataPayload)
      .length;

  StickerDevice add(String id) =>
      _devices[id] = StickerDevice(id, _serviceFor);

  void remove(String id) => _devices.remove(id);

  StickerSyncService _serviceFor(StickerDevice device) => StickerSyncService(
        store: device.store,
        conversationIds: () => device.conversations,
        hasOtherDevices: () async => _devices.length > 1,
        isOwnDevice: (id, _) async => _devices.containsKey(id),
        send: (conversationId, body, toDeviceId) async {
          sent.add(body);
          if (dropMessages) return;
          final payload = StickerSyncPayload.tryDecode(body)!;
          if (dropData && payload is StickerDataPayload) return;
          for (final other in _devices.values) {
            if (other.id == device.id) continue;
            if (toDeviceId != null && other.id != toDeviceId) continue;
            await other.service.applyInbound(
              conversationId: conversationId,
              payload: payload,
              senderDeviceId: device.id,
              myDeviceId: other.id,
            );
          }
        },
        upload: (bytes, mimeType) async {
          final key = 'upload-${_uploaded.length}';
          _uploaded[key] = bytes;
          return key;
        },
        download: (descriptor) async => _uploaded[descriptor]!,
        editDelay: Duration.zero,
      );

  /// Lets queued work on every device finish, including what it triggers.
  Future<void> settle() async {
    for (var round = 0; round < 8; round++) {
      await pumpEventQueue();
      for (final device in _devices.values.toList()) {
        await device.idle;
      }
    }
  }

  void dispose() {
    for (final device in _devices.values) {
      device.shutDown();
    }
  }
}
