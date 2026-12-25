/// One inbound message still owed a `delivered` receipt — queued in
/// `DeliveredReceiptBatcher` until it rides out in a batched receipt.
class PendingDeliveredReceipt {
  const PendingDeliveredReceipt({
    required this.envelopeId,
    required this.serverTs,
    this.clientMsgId,
  });

  /// The envelope id the message arrived under (older senders match on it).
  final String envelopeId;

  /// The sender's own message id — the only name that survives a fan-out or a
  /// resend.
  final String? clientMsgId;

  /// When the server stored the message; orders the confirmed watermark.
  final DateTime serverTs;

  /// Both names, as the receipt carries them.
  List<String> get ids => [envelopeId, ?clientMsgId];

  /// [serverTs] at the watermark's granularity (milliseconds — what the local
  /// database keeps, so a reloaded message compares exactly).
  int get serverTsMs => serverTs.millisecondsSinceEpoch;
}
