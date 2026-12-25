import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/message_control.dart';
import 'notifier_service_host.dart';

/// Lets a device that is missing history (a freshly linked one, e.g. the web
/// client) ASK this account's other devices to replay it.
///
/// The automatic replay is one-shot per (device, chat); if it was lost, or the
/// device was already in the group, nothing ever retries it. A request has no
/// such marker: any own device that still holds the history re-sends it.
///
/// The requester sends `history_request` to its OWN other devices only. The
/// responder honors it only from one of our own devices and replays through
/// the same backfill path the link hand-off uses (own device only, never the
/// peer); the receiver dedups, so asking twice is harmless.
class HistorySyncService {
  HistorySyncService(
    this._host, {
    required Iterable<String> Function() conversationIds,
    required Future<void> Function(String conversationId, String body)
        sendSelfControl,
    required Future<void> Function(String conversationId, String deviceId)
        replayHistoryTo,
    Duration replayCooldown = const Duration(minutes: 2),
    DateTime Function() now = DateTime.now,
  })  : _conversationIds = conversationIds,
        _send = sendSelfControl,
        _replay = replayHistoryTo,
        _cooldown = replayCooldown,
        _now = now;

  final NotifierServiceHost _host;
  final Iterable<String> Function() _conversationIds;
  final Future<void> Function(String, String) _send;
  final Future<void> Function(String, String) _replay;
  final Duration _cooldown;
  final DateTime Function() _now;

  /// When each (device, chat) was last replayed, so a repeated tap can't make
  /// this device re-encrypt the same history over and over.
  final Map<String, DateTime> _lastReplay = {};

  /// Asks the other devices to replay every chat to this one. Returns how many
  /// chats a request was sent for. A chat this device cannot encrypt for yet
  /// (not in its group) is skipped; the rest still go out.
  Future<int> requestAll() async {
    var sent = 0;
    for (final id in _conversationIds().toList()) {
      if (await requestConversation(id)) sent++;
    }
    return sent;
  }

  /// Asks the other devices to replay one chat to this one. False when the
  /// request could not be sent (e.g. this device is not in the chat's group
  /// yet), so the caller can try again later.
  Future<bool> requestConversation(String conversationId) async {
    try {
      await _send(
          conversationId, const MessageControl.historyRequest().encode());
      return true;
    } catch (e) {
      debugPrint('history request for $conversationId failed: $e');
      return false;
    }
  }

  /// Applies an inbound `history_request` (called inside the conversation's
  /// lock, so the replay itself, which takes that lock, is scheduled after it).
  Future<void> applyInbound({
    required String conversationId,
    required MessageControl control,
    required String senderDeviceId,
    required String myDeviceId,
  }) async {
    if (!control.isHistoryRequest) return;
    if (senderDeviceId == myDeviceId) return;
    if (!await _host.isMyDeviceWarm(senderDeviceId, myDeviceId)) return;
    if (_host.conversation(conversationId) == null) return;
    final key = '$senderDeviceId|$conversationId';
    final last = _lastReplay[key];
    final now = _now();
    if (last != null && now.difference(last) < _cooldown) return;
    _lastReplay[key] = now;
    unawaited(Future(() async {
      try {
        await _replay(conversationId, senderDeviceId);
      } catch (e) {
        debugPrint('history replay to $senderDeviceId for $conversationId '
            'failed: $e');
        _lastReplay.remove(key);
      }
    }));
  }
}
