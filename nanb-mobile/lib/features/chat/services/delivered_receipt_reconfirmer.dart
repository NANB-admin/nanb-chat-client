import '../models/conversation.dart';
import '../models/conversation_kind.dart';
import '../models/message_kind.dart';
import '../models/pending_delivered_receipt.dart';
import 'delivered_receipt_batcher.dart';
import 'delivered_receipt_watermark_store.dart';

/// Heals `delivered` receipts that never went out.
///
/// The receipt fired at receive time is best-effort: a flaky socket (typically
/// the catch-up right after the recipient foregrounds) or the app being killed
/// before it left can drop it, and the envelope is already acked, so nothing
/// ever re-triggers it — the SENDER sits on a single ✓ forever. So on each
/// catch-up we queue a receipt for every recent inbound 1:1 message ABOVE the
/// conversation's confirmed watermark ([DeliveredReceiptWatermarkStore]),
/// instead of re-sending to every chat on every reconnect. Receipts are
/// idempotent + monotonic on the sender, so a redundant one is harmless.
class DeliveredReceiptReconfirmer {
  DeliveredReceiptReconfirmer({
    required DeliveredReceiptBatcher batcher,
    required DeliveredReceiptWatermarkStore watermarks,
    this.perConversationLimit = 50,
  })  : _batcher = batcher,
        _watermarks = watermarks;

  final DeliveredReceiptBatcher _batcher;
  final DeliveredReceiptWatermarkStore _watermarks;

  /// How many of a conversation's most recent inbound messages are considered
  /// — bounds the work to the loaded window.
  final int perConversationLimit;

  /// Queues the unconfirmed receipts of every 1:1 in [conversations].
  Future<void> reconfirm(Iterable<Conversation> conversations) async {
    for (final convo in conversations.toList()) {
      // Only 1:1 visible content gets delivered receipts; a blocked contact
      // gets none.
      if (convo.kind != ConversationKind.oneToOne || convo.blocked) continue;
      final int? watermark;
      try {
        watermark = await _watermarks.watermarkOf(convo.id);
      } catch (_) {
        continue; // unreadable store: leave this chat for the next pass
      }
      final owed = <PendingDeliveredReceipt>[];
      var considered = 0;
      for (final m in convo.messages.reversed) {
        if (considered >= perConversationLimit) break;
        if (m.mine || m.kind == MessageKind.system || m.envelopeId.isEmpty) {
          continue;
        }
        considered++;
        final receipt = PendingDeliveredReceipt(
          envelopeId: m.envelopeId,
          clientMsgId: m.clientMsgId,
          serverTs: m.serverTs,
        );
        if (watermark == null || receipt.serverTsMs > watermark) {
          owed.add(receipt);
        }
      }
      _batcher.seed(convo.id, owed.reversed.toList());
    }
  }
}
