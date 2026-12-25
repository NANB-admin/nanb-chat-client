import 'package:flutter/foundation.dart';

/// What we decided about a 1:1 peer. It outlives the conversation row, so
/// deleting a chat does not turn a known contact back into a stranger.
@immutable
class ContactRecord {
  const ContactRecord({
    required this.peerAccountId,
    required this.conversationId,
    this.accepted = false,
    this.blocked = false,
    this.verified = false,
    this.deleted = false,
    this.identityPubKey = const [],
  });

  final String peerAccountId;
  final String conversationId;
  final bool accepted;
  final bool blocked;
  final bool verified;

  /// The chat was deleted and nothing visible has arrived since.
  final bool deleted;

  /// The peer identity key the decision was made about.
  final List<int> identityPubKey;

  ContactRecord copyWith({
    bool? accepted,
    bool? blocked,
    bool? verified,
    bool? deleted,
    List<int>? identityPubKey,
  }) =>
      ContactRecord(
        peerAccountId: peerAccountId,
        conversationId: conversationId,
        accepted: accepted ?? this.accepted,
        blocked: blocked ?? this.blocked,
        verified: verified ?? this.verified,
        deleted: deleted ?? this.deleted,
        identityPubKey: identityPubKey ?? this.identityPubKey,
      );

  Map<String, Object> toJson() => {
        'account': peerAccountId,
        'conversation': conversationId,
        'accepted': accepted,
        'blocked': blocked,
        'verified': verified,
        'deleted': deleted,
        'key': identityPubKey,
      };

  /// Null when [json] is not a readable record.
  static ContactRecord? fromJson(Map<Object?, Object?> json) {
    final account = json['account'];
    final conversation = json['conversation'];
    final key = json['key'];
    if (account is! String || conversation is! String || key is! List) {
      return null;
    }
    return ContactRecord(
      peerAccountId: account,
      conversationId: conversation,
      accepted: json['accepted'] == true,
      blocked: json['blocked'] == true,
      verified: json['verified'] == true,
      deleted: json['deleted'] == true,
      identityPubKey: key.whereType<int>().toList(growable: false),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ContactRecord &&
      other.peerAccountId == peerAccountId &&
      other.conversationId == conversationId &&
      other.accepted == accepted &&
      other.blocked == blocked &&
      other.verified == verified &&
      other.deleted == deleted &&
      listEquals(other.identityPubKey, identityPubKey);

  @override
  int get hashCode => Object.hash(peerAccountId, conversationId, accepted,
      blocked, verified, deleted, Object.hashAll(identityPubKey));
}
