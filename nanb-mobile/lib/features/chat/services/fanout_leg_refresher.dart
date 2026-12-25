import 'dart:convert';

import '../../../core/crypto/crypto_bridge.dart';
import '../../../core/models/envelope.dart' as wire;
import '../../../core/network/api_client.dart';
import '../models/chat_message.dart';
import '../models/pending_fanout_leg.dart';
import 'notifier_service_host.dart';
import 'resend_wire_body.dart';

/// Decides what a late copy of a message should carry now.
///
/// Newer messages have usually gone out since the first attempt, and MLS can't
/// open a sender's old ciphertext behind them, so an MLS copy is encrypted again
/// from the stored message. That also means a message unsent or deleted since is
/// not sent, and a disappearing message's timer is not restarted.
class FanoutLegRefresher {
  FanoutLegRefresher({
    required NotifierServiceHost host,
    required CryptoBridge crypto,
    DateTime Function()? clock,
  })  : _host = host,
        _crypto = crypto,
        _clock = clock ?? (() => DateTime.now().toUtc());

  final NotifierServiceHost _host;
  final CryptoBridge _crypto;
  final DateTime Function() _clock;

  /// The submit to make for [leg], or null when it must be dropped. Takes the
  /// conversation's lock, so the caller must not hold it.
  Future<SubmitMessagePayload?> refresh(PendingFanoutLeg leg) async {
    final clientMsgId = leg.clientMsgId;
    if (clientMsgId == null ||
        leg.payload.envelopeType != wire.EnvelopeType.mlsApplication) {
      return _replay(leg);
    }
    final conversationId = leg.payload.conversationId;
    return _host.runLocked(conversationId, () async {
      final message = await _message(leg, clientMsgId);
      if (message == null) return null;
      final now = _clock();
      // Our own copy gets its expiry on ack; before that, count from the leg.
      final ttl = leg.payload.ttlSeconds;
      final expiresAt = message.expiresAt ??
          (ttl == null ? null : _created(leg).add(Duration(seconds: ttl)));
      final body = buildResendWireBody(
          message.copyWith(clientMsgId: clientMsgId, expiresAt: expiresAt),
          now: now);
      if (body == null) return null;
      return _payload(
        leg,
        ciphertext: await _crypto.encrypt(
            groupId: conversationId, plaintext: utf8.encode(body)),
        ttlSeconds: expiresAt?.difference(now).inSeconds,
      );
    });
  }

  Future<ChatMessage?> _message(
      PendingFanoutLeg leg, String clientMsgId) async {
    final conversation = _host.conversation(leg.payload.conversationId);
    if (conversation == null) return null;
    for (final m in conversation.messages) {
      if (m.mine &&
          (m.clientMsgId == clientMsgId || m.outboxId == clientMsgId)) {
        return m;
      }
    }
    // Paged out of memory, perhaps.
    final envelopeId = leg.envelopeId;
    return (envelopeId == null
            ? null
            : await _host.db.getMessage(envelopeId)) ??
        await _host.db.getMessage(clientMsgId);
  }

  SubmitMessagePayload? _replay(PendingFanoutLeg leg) {
    final ttl = leg.payload.ttlSeconds;
    if (ttl == null) return leg.payload;
    final remaining = ttl - _clock().difference(_created(leg)).inSeconds;
    if (remaining <= 0) return null;
    return _payload(leg,
        ciphertext: leg.payload.ciphertext, ttlSeconds: remaining);
  }

  static DateTime _created(PendingFanoutLeg leg) =>
      DateTime.fromMillisecondsSinceEpoch(leg.createdAtMs, isUtc: true);

  static SubmitMessagePayload _payload(
    PendingFanoutLeg leg, {
    required List<int> ciphertext,
    required int? ttlSeconds,
  }) =>
      SubmitMessagePayload(
        conversationId: leg.payload.conversationId,
        envelopeType: leg.payload.envelopeType,
        recipientAccountId: leg.payload.recipientAccountId,
        recipientDeviceId: leg.payload.recipientDeviceId,
        ciphertext: ciphertext,
        ttlSeconds: ttlSeconds,
        pushKind: leg.payload.pushKind,
      );
}
