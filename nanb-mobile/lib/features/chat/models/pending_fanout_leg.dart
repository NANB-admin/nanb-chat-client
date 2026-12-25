import '../../../core/network/api_client.dart';

/// One recipient device's copy of a fanned-out message that has not been
/// accepted by the server yet. Kept on disk so it outlives the app.
class PendingFanoutLeg {
  const PendingFanoutLeg({
    required this.id,
    required this.createdAtMs,
    required this.payload,
    this.clientMsgId,
    this.envelopeId,
  });

  final String id;
  final int createdAtMs;

  /// The submit as first built: already encrypted, not yet sealed.
  final SubmitMessagePayload payload;

  /// The message this is a copy of, so it can be re-encrypted from what is
  /// stored (or dropped, once that is gone).
  final String? clientMsgId;
  final String? envelopeId;

  Map<String, Object?> toJson() => {
        'id': id,
        'at': createdAtMs,
        'client_msg_id': clientMsgId,
        'envelope_id': envelopeId,
        'conversation_id': payload.conversationId,
        'envelope_type': payload.envelopeType,
        'recipient_account_id': payload.recipientAccountId,
        'recipient_device_id': payload.recipientDeviceId,
        'ciphertext': payload.ciphertext,
        'ttl_seconds': payload.ttlSeconds,
        'push_kind': payload.pushKind,
      };

  factory PendingFanoutLeg.fromJson(Map<String, Object?> json) =>
      PendingFanoutLeg(
        id: json['id'] as String,
        createdAtMs: json['at'] as int,
        clientMsgId: json['client_msg_id'] as String?,
        envelopeId: json['envelope_id'] as String?,
        payload: SubmitMessagePayload(
          conversationId: json['conversation_id'] as String,
          envelopeType: json['envelope_type'] as String,
          recipientAccountId: json['recipient_account_id'] as String,
          recipientDeviceId: json['recipient_device_id'] as String,
          ciphertext: (json['ciphertext'] as List<Object?>).cast<int>(),
          ttlSeconds: json['ttl_seconds'] as int?,
          pushKind: json['push_kind'] as String?,
        ),
      );
}
