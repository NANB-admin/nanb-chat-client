import 'package:flutter/foundation.dart';

import '../models/contact_record.dart';
import '../models/conversation.dart';
import '../models/conversation_kind.dart';
import '../models/message_kind.dart';
import '../models/system_event.dart';
import 'contact_record_store.dart';

/// The rules for [ContactRecord]s: what a live 1:1 says about its peer, and
/// what a recreated 1:1 gets back from that.
class ContactBook {
  ContactBook(this._store);

  final ContactRecordStore _store;

  Future<void> load() => _store.load();

  Future<void> flush() => _store.flush();

  Future<void> clear() => _store.clear();

  /// Records the decisions visible on [conversations]. A pending request is not
  /// a decision, so it can't change what was accepted or which key is pinned.
  void observe(Iterable<Conversation> conversations) {
    if (!_store.isLoaded) return;
    for (final c in conversations) {
      if (!_isKnownPeer(c)) continue;
      final old = _store.of(c.peerAccountId);
      if (old == null && c.pending && !c.blocked) continue;
      final base = old ??
          ContactRecord(
              peerAccountId: c.peerAccountId, conversationId: c.id);
      final decided = !c.pending;
      _store.put(base.copyWith(
        accepted: decided ? true : null,
        blocked: c.blocked,
        verified: decided ? c.verified : null,
        deleted: base.deleted && !_hasVisible(c),
        identityPubKey: decided && c.peerIdentityPubKey.isNotEmpty
            ? c.peerIdentityPubKey
            : null,
      ));
    }
  }

  /// Gives a newly created 1:1 back what was decided about [peerAccountId].
  /// [userInitiated] is true when the user (or their other device) opened the
  /// chat, so it is never turned into a request.
  Conversation restore(
    Conversation convo,
    String peerAccountId, {
    bool userInitiated = false,
  }) {
    final record = _store.of(peerAccountId);
    if (record == null) return convo;
    final key = convo.peerIdentityPubKey;
    final pinned = record.identityPubKey;
    final sameKey =
        pinned.isEmpty || (key.isNotEmpty && listEquals(pinned, key));
    if (!sameKey) {
      return convo.copyWith(
        pending: !userInitiated,
        verified: false,
        blocked: record.blocked,
      );
    }
    return convo.copyWith(
      pending: record.accepted ? false : null,
      verified: record.verified,
      blocked: record.blocked,
    );
  }

  /// [convo] is being deleted: remember its decisions, and keep it out of the
  /// list if control traffic recreates it.
  void noteDeleted(Conversation convo) {
    if (!_store.isLoaded || !_isKnownPeer(convo)) return;
    observe([convo]);
    final record = _store.of(convo.peerAccountId) ??
        ContactRecord(
          peerAccountId: convo.peerAccountId,
          conversationId: convo.id,
        );
    _store.put(record.copyWith(deleted: true));
  }

  /// The user deliberately opened a chat with this peer again.
  void noteReopened(String peerAccountId) {
    final record = _store.of(peerAccountId);
    if (record != null) _store.put(record.copyWith(deleted: false));
  }

  /// A deleted chat that came back with nothing for the user to see.
  bool isHidden(Conversation convo) =>
      _isKnownPeer(convo) &&
      !convo.blocked &&
      (_store.of(convo.peerAccountId)?.deleted ?? false) &&
      !_hasVisible(convo);

  /// Conversation ids of blocked peers, including deleted chats.
  Iterable<String> get blockedConversationIds => [
        for (final r in _store.all)
          if (r.blocked) r.conversationId,
      ];

  bool _isKnownPeer(Conversation c) =>
      c.kind == ConversationKind.oneToOne && c.peerAccountId.isNotEmpty;

  /// Call log lines are system messages, but a missed call is something to see.
  bool _hasVisible(Conversation c) => c.messages.any((m) =>
      m.kind != MessageKind.system ||
      SystemEvent.tryDecode(m.body)?.kind == SystemEventKind.call);
}
