import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/sticker.dart';
import '../models/sticker_index.dart';
import '../models/sticker_sync_item.dart';
import '../models/sticker_sync_payload.dart';
import 'user_sticker_store.dart';

/// Keeps the user's stickers, their order and their deletions the same on all
/// of their devices.
///
/// - Each device says what it has and what it deleted ([tick], on connect and
///   every few hours). A device holding more sends the missing stickers; one
///   holding less answers with its own state so they get sent to it.
/// - A sticker added or removed here is shared right away.
///
/// Images go as encrypted uploads only this account can download. Uploads
/// expire, so a device linked later simply gets a fresh copy. Everything is
/// sent to the user's own devices only, inside a chat those devices share, and
/// honored only from an own device.
class StickerSyncService {
  StickerSyncService({
    required UserStickerStore store,
    required Iterable<String> Function() conversationIds,
    required Future<bool> Function() hasOtherDevices,
    required Future<bool> Function(String deviceId, String myDeviceId)
        isOwnDevice,
    required Future<void> Function(
            String conversationId, String body, String? toDeviceId)
        send,
    required Future<String> Function(List<int> bytes, String mimeType) upload,
    required Future<List<int>> Function(String descriptor) download,
    this.interval = const Duration(hours: 6),
    this.editDelay = const Duration(seconds: 2),
    this.resendCooldown = const Duration(minutes: 2),
    DateTime Function() now = DateTime.now,
  })  : _store = store,
        _conversationIds = conversationIds,
        _hasOtherDevices = hasOtherDevices,
        _isOwnDevice = isOwnDevice,
        _send = send,
        _upload = upload,
        _download = download,
        _now = now {
    _editSub = store.edits.listen(_onEdit);
  }

  /// Most stickers listed in one message.
  static const int itemsPerMessage = 20;

  /// Larger downloads are refused; stickers are far smaller.
  static const int maxStickerBytes = 5 * 1024 * 1024;

  final UserStickerStore _store;

  /// Chats this device can send in, most recently active first.
  final Iterable<String> Function() _conversationIds;
  final Future<bool> Function() _hasOtherDevices;
  final Future<bool> Function(String, String) _isOwnDevice;
  final Future<void> Function(String, String, String?) _send;
  final Future<String> Function(List<int>, String) _upload;
  final Future<List<int>> Function(String) _download;
  final DateTime Function() _now;
  final Duration interval;
  final Duration editDelay;
  final Duration resendCooldown;

  late final StreamSubscription<Sticker> _editSub;
  Timer? _editTimer;
  final Set<String> _edited = {};
  DateTime? _stateSentAt;

  /// When each sticker was last uploaded for a device (or for all of them), so
  /// overlapping requests don't upload it again and again.
  final Map<String, DateTime> _sentAt = {};

  /// Bumped by [reset] and [dispose]; work queued before then is dropped.
  int _generation = 0;

  Future<void> _tail = Future<void>.value();

  /// Completes when all work queued so far has finished.
  Future<void> get idle => _tail;

  /// Shares this device's sticker state if it hasn't done so recently. Does
  /// nothing without another device, or a chat to reach it through.
  Future<void> tick() => _enqueue(() async {
        final last = _stateSentAt;
        if (last != null && _now().difference(last) < interval) return;
        final conversationId = _conversationIds().firstOrNull;
        if (conversationId == null || !await _hasOtherDevices()) return;
        await _sendState(conversationId, null, isReply: false);
        _stateSentAt = _now();
      });

  /// Takes a sticker payload from another device. Returns as soon as the sender
  /// is checked: the work (which sends, and so needs the chat's lock the caller
  /// may be holding) is queued.
  Future<void> applyInbound({
    required String conversationId,
    required StickerSyncPayload payload,
    required String senderDeviceId,
    required String myDeviceId,
  }) async {
    if (senderDeviceId == myDeviceId) return;
    if (!await _isOwnDevice(senderDeviceId, myDeviceId)) return;
    unawaited(_enqueue(() => switch (payload) {
          StickerStatePayload() =>
            _applyState(conversationId, senderDeviceId, payload),
          StickerDataPayload() => _applyData(payload),
        }));
  }

  /// Forgets everything pending (the account on this device is changing).
  void reset() {
    _generation++;
    _editTimer?.cancel();
    _edited.clear();
    _sentAt.clear();
    _stateSentAt = null;
  }

  void dispose() {
    reset();
    unawaited(_editSub.cancel());
  }

  Future<void> _enqueue(Future<void> Function() body) {
    final generation = _generation;
    return _tail = _tail.then((_) async {
      if (generation != _generation) return;
      try {
        await body();
      } catch (e) {
        debugPrint('sticker sync failed: $e');
      }
    });
  }

  /// Collects a burst of edits (an import adds many at once) into one send.
  void _onEdit(Sticker sticker) {
    _edited.add(sticker.id);
    _editTimer?.cancel();
    _editTimer = Timer(editDelay, () => unawaited(_enqueue(_shareEdits)));
  }

  Future<void> _shareEdits() async {
    final names = _edited.toList();
    _edited.clear();
    final conversationId = _conversationIds().firstOrNull;
    if (conversationId == null || !await _hasOtherDevices()) {
      _stateSentAt = null; // The next tick shares it.
      return;
    }
    final held = (await _store.snapshot()).items;
    // A removed-then-added sticker must go out again, whatever the cooldown.
    for (final name in names) {
      _sentAt.removeWhere((key, _) => key.endsWith('|$name'));
    }
    await _sendStickers(
        conversationId, names.where(held.containsKey).toList(), null);
    // Carries the deletions.
    await _sendState(conversationId, null, isReply: false);
  }

  Future<void> _sendState(String conversationId, String? toDeviceId,
      {required bool isReply}) async {
    final state =
        StickerStatePayload(await _store.snapshot(), isReply: isReply);
    await _send(conversationId, state.encode(), toDeviceId);
  }

  Future<void> _applyState(String conversationId, String senderDeviceId,
      StickerStatePayload payload) async {
    final theirs = payload.index;
    await _store.applyRemoteState(theirs);
    final mine = await _store.snapshot();
    final theyLack = _missingFrom(theirs, mine);
    if (theyLack.isNotEmpty) {
      await _sendStickers(conversationId, theyLack, senderDeviceId);
    }
    // Answer when they hold more than this device, so it gets sent here, or
    // still hold something deleted here, so they learn of the deletion.
    if (!payload.isReply &&
        (_missingFrom(mine, theirs).isNotEmpty ||
            _holdsDeleted(theirs, mine))) {
      await _sendState(conversationId, senderDeviceId, isReply: true);
    }
  }

  /// Whether [holder] still has a sticker [other] deleted after it was added.
  static bool _holdsDeleted(StickerIndex holder, StickerIndex other) =>
      holder.items.entries.any(
          (e) => (other.deleted[e.key] ?? -1) >= e.value.addedAtMs);

  /// Stickers [source] holds that [target] neither holds nor deleted since.
  static List<String> _missingFrom(StickerIndex target, StickerIndex source) => [
        for (final e in source.items.entries)
          if (!target.items.containsKey(e.key) &&
              e.value.addedAtMs > (target.deleted[e.key] ?? -1))
            e.key,
      ];

  Future<void> _sendStickers(
      String conversationId, List<String> names, String? toDeviceId) async {
    final generation = _generation;
    final held = (await _store.snapshot()).items;
    var batch = <StickerSyncItem>[];
    Future<void> flush() async {
      if (batch.isEmpty || generation != _generation) return;
      await _send(
          conversationId, StickerDataPayload(batch).encode(), toDeviceId);
      for (final item in batch) {
        _sentAt['${toDeviceId ?? '*'}|${item.name}'] = _now();
      }
      batch = [];
    }

    for (final name in names) {
      if (generation != _generation) return;
      final entry = held[name];
      if (entry == null || _sentRecently(name, toDeviceId)) continue;
      final bytes = await _store.read(Sticker.user(name));
      if (bytes == null) continue;
      final String descriptor;
      try {
        descriptor = await _upload(bytes, Sticker.mimeTypeFor(name));
      } catch (e) {
        debugPrint('sticker upload failed: $e');
        continue; // A later state exchange asks for it again.
      }
      batch.add(StickerSyncItem(
          name: name, entry: entry, descriptor: descriptor));
      if (batch.length >= itemsPerMessage) await flush();
    }
    await flush();
  }

  bool _sentRecently(String name, String? toDeviceId) {
    for (final target in {'*', ?toDeviceId}) {
      final at = _sentAt['$target|$name'];
      if (at != null && _now().difference(at) < resendCooldown) return true;
    }
    return false;
  }

  Future<void> _applyData(StickerDataPayload payload) async {
    final generation = _generation;
    for (final item in payload.items) {
      final mine = await _store.snapshot();
      if (mine.items.containsKey(item.name)) {
        await _store.applyRemoteState(
            StickerIndex(items: {item.name: item.entry}));
        continue;
      }
      final deletedAt = mine.deleted[item.name];
      if (deletedAt != null && deletedAt >= item.entry.addedAtMs) continue;
      try {
        final bytes = await _download(item.descriptor);
        if (generation != _generation) return;
        if (bytes.length > maxStickerBytes) continue;
        await _store.applyRemoteSticker(item.name, bytes, item.entry);
      } catch (e) {
        debugPrint('sticker download failed: $e');
      }
    }
  }
}
