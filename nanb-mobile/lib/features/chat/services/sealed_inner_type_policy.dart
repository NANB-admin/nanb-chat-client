import '../../../core/models/envelope.dart' as wire;

/// Which envelope types may legitimately appear INSIDE a sealed-sender layer,
/// and which may only appear there.
///
/// The inner type is chosen by the sender, so it must never be trusted to name
/// a server-originated or ephemeral type (`delivery_status`, `devices_changed`,
/// `typing`) or to nest another seal (`sealed`, an unbounded-recursion CPU
/// DoS). Depth is therefore exactly one.
class SealedInnerTypePolicy {
  const SealedInnerTypePolicy._();

  /// Types a sender actually seals: the three MLS payloads, the ratchet
  /// fallback, the background isolate's signed delivered receipt and group
  /// recovery requests.
  static const Set<String> allowedInner = {
    wire.EnvelopeType.mlsWelcome,
    wire.EnvelopeType.mlsApplication,
    wire.EnvelopeType.mlsHandshake,
    wire.EnvelopeType.textLegacy,
    wire.EnvelopeType.deliveredReceipt,
    wire.EnvelopeType.groupRecovery,
  };

  /// Types that are only ever sent inside a seal (the receipt is never
  /// unsealed on the wire, since the background isolate always seals it).
  static const Set<String> sealedOnly = {
    wire.EnvelopeType.deliveredReceipt,
  };

  /// True when [type] may be the inner type of an unsealed record.
  static bool isAllowedInner(String type) => allowedInner.contains(type);

  /// True when an envelope of [type] that arrived with no seal around it must
  /// be refused.
  static bool isRefusedOutsideSeal(String type) => sealedOnly.contains(type);
}
