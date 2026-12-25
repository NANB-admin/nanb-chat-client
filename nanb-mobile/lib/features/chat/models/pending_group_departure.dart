/// An account that left a group and whose MLS leaves are still to be removed.
class PendingGroupDeparture {
  const PendingGroupDeparture({
    required this.conversationId,
    required this.accountId,
    required this.deviceIds,
    required this.seenAtMs,
  });

  final String conversationId;
  final String accountId;
  final List<String> deviceIds;

  /// When this device learned of it; the fallback turns count from here.
  final int seenAtMs;

  bool isSameAs(String conversationId, String accountId) =>
      this.conversationId == conversationId && this.accountId == accountId;

  Map<String, Object?> toJson() => {
        'conversation_id': conversationId,
        'account_id': accountId,
        'device_ids': deviceIds,
        'at': seenAtMs,
      };

  factory PendingGroupDeparture.fromJson(Map<String, Object?> json) =>
      PendingGroupDeparture(
        conversationId: json['conversation_id'] as String,
        accountId: json['account_id'] as String,
        deviceIds: (json['device_ids'] as List<Object?>).cast<String>(),
        seenAtMs: json['at'] as int,
      );
}
