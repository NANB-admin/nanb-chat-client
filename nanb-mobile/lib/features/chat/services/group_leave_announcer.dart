import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/crypto/crypto_bridge.dart';
import '../../../core/models/envelope.dart' as wire;
import '../../../core/network/api_client.dart';
import '../../../core/push/push_kind.dart';
import '../models/conversation.dart';
import '../models/message_control.dart';
import 'fanout_leg_retry.dart';

/// The leaving side of a group: tells every other member device that this
/// account left. MLS forbids committing our own removal, so one of the members
/// does that (see `GroupDepartureService`).
class GroupLeaveAnnouncer {
  GroupLeaveAnnouncer({
    required CryptoBridge crypto,
    required FanoutLegRetry outbox,
  })  : _crypto = crypto,
        _outbox = outbox;

  final CryptoBridge _crypto;
  final FanoutLegRetry _outbox;
  final Set<Future<void>> _sending = {};

  /// Returns once the notices are encrypted and written down, which is all that
  /// needs the live group; they are sent in the background. Never throws.
  Future<void> announce(Conversation convo, String selfDeviceId) async {
    final others =
        convo.members.where((m) => m.deviceId != selfDeviceId).toList();
    if (others.isEmpty) return;
    try {
      final ciphertext = await _crypto.encrypt(
        groupId: convo.id,
        plaintext: utf8.encode(const MessageControl.groupLeave().encode()),
      );
      final legs = await _outbox.holdAll([
        for (final m in others)
          SubmitMessagePayload(
            conversationId: convo.id,
            envelopeType: wire.EnvelopeType.mlsApplication,
            recipientAccountId: m.accountId,
            recipientDeviceId: m.deviceId,
            ciphertext: ciphertext,
            pushKind: PushKind.silent,
          ),
      ]);
      late final Future<void> sending;
      sending =
          _outbox.sendHeld(legs).whenComplete(() => _sending.remove(sending));
      _sending.add(sending);
      unawaited(sending);
    } catch (e) {
      debugPrint('leave-group: could not announce on ${convo.id}: $e');
    }
  }

  /// Waits, up to [timeout], for the first attempt at every notice.
  Future<void> settled({Duration timeout = const Duration(seconds: 15)}) =>
      Future.wait(_sending.toList())
          .timeout(timeout, onTimeout: () => const []);
}
