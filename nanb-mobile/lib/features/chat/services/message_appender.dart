import 'dart:async';
import 'dart:convert';

import '../../../core/models/envelope.dart' as wire;
import '../../../core/push/local_notifications.dart';
import '../../calls/models/call_signal.dart';
import '../media_pipeline.dart';
import '../models/chat_message.dart';
import '../models/client_msg_id_header.dart';
import '../models/extension_header.dart';
import 'unknown_control.dart';
import '../models/conversation_kind.dart';
import '../models/forward_marker.dart';
import '../models/history_backfill.dart';
import '../models/message_control.dart';
import '../models/message_kind.dart';
import '../models/pending_delivered_receipt.dart';
import '../models/privacy_header.dart';
import '../models/receive_phase.dart';
import '../models/reply_ref.dart';
import '../models/sticker_sync_payload.dart';
import '../models/system_event.dart';
import '../models/topic_control.dart';
import 'topic_service.dart';
import '../models/ttl_header.dart';
import '../models/view_once_header.dart';
import 'blocked_peer_gate.dart';
import 'control_receiver.dart';
import 'deleted_message_log.dart';
import 'delivered_receipt_batcher.dart';
import 'incoming_chime.dart';
import 'notifier_service_host.dart';
import 'receive_phase_clock.dart';

/// The common post-decrypt path every inbound envelope funnels through after
/// its handler decrypts it: split the prefix headers (TTL → privacy → reply →
/// forward), route control / call-signal / history-backfill / sticker /
/// group-info payloads, else build the visible [ChatMessage], append it, bump unread,
/// ack the server, and fire a delivered receipt. ALWAYS invoked inside the
/// conversation's decrypt lock, so it mutates live state directly (never
/// re-takes the lock). Extracted from `ConversationsNotifier`.
class MessageAppender {
  MessageAppender({
    TopicService? topics,
    DeletedMessageLog? deletedMessages,
    required NotifierServiceHost host,
    required ControlReceiver controlReceiver,
    required DeliveredReceiptBatcher deliveredReceipts,
    required void Function(String, CallSignal, String)? Function()
        callSignalHandler,
    Future<void> Function(String conversationId, String accountId)?
        onMemberJoined,
    Future<void> Function(
            String conversationId, String senderDeviceId, String accountId)?
        onMemberRemoved,
    required Future<void> Function(
            String convoId, String senderDeviceId, SystemEvent ev)
        applyGroupInfo,
    LocalNotifications? notifications,
    bool Function()? appInForeground,
    String? Function()? activeConversationId,
    bool Function(String envelopeId)? isCatchupEnvelope,
    void Function(wire.Envelope env, String myDeviceId)? onRebuildRequested,
    IncomingChime? chime,
    ReceivePhaseClock? phaseClock,
    Future<void> Function(String conversationId, StickerSyncPayload payload,
            String senderDeviceId, String myDeviceId)?
        applyStickerSync,
  })  : _deletedMessages = deletedMessages,
        _phaseClock = phaseClock,
        _applyStickerSync = applyStickerSync,
        _topics = topics,
        _onRebuildRequested = onRebuildRequested,
        _chime = chime,
        _host = host,
        _controlReceiver = controlReceiver,
        _deliveredReceipts = deliveredReceipts,
        _callSignalHandler = callSignalHandler,
        _onMemberJoined = onMemberJoined,
        _onMemberRemoved = onMemberRemoved,
        _applyGroupInfo = applyGroupInfo,
        _notifications = notifications,
        _appInForeground = appInForeground ?? (() => true),
        _activeConversationId = activeConversationId ?? (() => null),
        _isCatchupEnvelope = isCatchupEnvelope ?? ((_) => false);

  /// A peer asked over ratchet for this 1:1's group to be rebuilt.
  final void Function(wire.Envelope env, String myDeviceId)? _onRebuildRequested;

  final ReceivePhaseClock? _phaseClock;

  /// Messages the user removed; a copy arriving again is not stored.
  final DeletedMessageLog? _deletedMessages;

  /// Hands over a sticker payload from another device; it does its own sender
  /// check. Null when this build doesn't sync stickers.
  final Future<void> Function(String, StickerSyncPayload, String, String)?
      _applyStickerSync;

  final NotifierServiceHost _host;

  /// Applies topic changes and places new messages. Null in tests that don't
  /// exercise topics.
  final TopicService? _topics;
  final ControlReceiver _controlReceiver;
  /// Coalesces the delivered receipts (one send per conversation per batch).
  final DeliveredReceiptBatcher _deliveredReceipts;
  final void Function(String, CallSignal, String)? Function() _callSignalHandler;
  final Future<void> Function(String, String, SystemEvent) _applyGroupInfo;

  /// Someone is a member (again): (conversation id, account id).
  final Future<void> Function(String, String)? _onMemberJoined;

  /// Someone says an account was removed: (conversation id, sender device id,
  /// account id). The receiver decides whether the sender may say so.
  final Future<void> Function(String, String, String)? _onMemberRemoved;

  /// Used to raise a local notification for an inbound message that arrived
  /// over the live socket while the app was backgrounded (see [append]). Null
  /// in tests that don't exercise notifications.
  final LocalNotifications? _notifications;
  final IncomingChime? _chime;

  /// Whether the app is currently in the foreground. When false, an inbound
  /// message needs its own notification — the FCM background isolate only runs
  /// when the socket is DOWN, but the socket is kept alive across backgrounding.
  final bool Function() _appInForeground;

  /// The conversation whose thread is currently OPEN (null if none). Together
  /// with [_appInForeground] this suppresses a notification ONLY for the chat
  /// the user is actively reading; every other case (background, chat list,
  /// another chat) still notifies.
  final String? Function() _activeConversationId;

  /// Whether [env]'s id belongs to the current (re)connect CATCHUP batch
  /// (backlog), as opposed to a genuinely live socket push. A backlog message
  /// was already covered by the FCM wakeup while the app was offline (or is
  /// unread the user is about to see on opening the app), so re-notifying it
  /// produces the "tapped the push → app reconnected → got pinged again"
  /// duplicate. Live pushes return false and still notify.
  final bool Function(String envelopeId) _isCatchupEnvelope;

  /// Process a decrypted [plaintext] for [env]: split headers, route control /
  /// call / backfill / group-info payloads, else append the visible message +
  /// ack + delivered receipt.
  Future<void> append({
    required wire.Envelope env,
    required String myDeviceId,
    required List<int> plaintext,
  }) async {
    final convoId = env.conversationId;

    // UTF-8 decode (sender encoded with utf8.encode). `allowMalformed: true`
    // means a corrupted byte renders as U+FFFD instead of throwing.
    final rawWireBody = utf8.decode(plaintext, allowMalformed: true);

    // Prefix headers ride at the FRONT of the body and are split off in
    // sender order — client-msg-id (outermost), then TTL, then privacy, then
    // reply, then forward marker.
    //
    // The client message id is a stable, sender-generated id used purely to
    // dedup a lost-ack auto-resend (see [ClientMsgIdHeader]); the dedup check
    // itself runs below, once we know this is a visible message.
    final cidSplit = ClientMsgIdHeader.split(rawWireBody);
    final String? clientMsgId = cidSplit?.$1.id;
    final extended = cidSplit?.$2 ?? rawWireBody;
    final topicId = ExtensionHeader.topicOf(extended);
    final afterCid = ExtensionHeader.strip(extended);

    // The disappearing TTL is sender-controlled: we expire our local copy at
    // serverTs + the SENDER's TTL, not the recipient's own setting.
    final ttlSplit = TtlHeader.split(afterCid);
    final DateTime? msgExpiresAt = ttlSplit == null
        ? null
        : env.serverTs.toUtc().add(Duration(seconds: ttlSplit.$1.ttlSeconds));
    final afterTtl = ttlSplit?.$2 ?? afterCid;
    final privSplit = PrivacyHeader.split(afterTtl);
    final PrivacyHeader? privHeader = privSplit?.$1;
    final afterPriv = privSplit?.$2 ?? afterTtl;
    final afterOnce = ViewOnceHeader.split(afterPriv);
    final bool viewOnce = afterOnce != null;
    final afterViewOnce = afterOnce ?? afterPriv;
    final replySplit = ReplyRef.split(afterViewOnce);
    final ReplyRef? replyRef = replySplit?.$1;
    final afterReply = replySplit?.$2 ?? afterViewOnce;
    final fwdRemainder = ForwardMarker.split(afterReply);
    final bool forwarded = fwdRemainder != null;
    final wireBody = fwdRemainder ?? afterReply;

    final fromBlockedPeer = await BlockedPeerGate(_host).holdsBack(
        conversationId: convoId,
        senderDeviceId: env.senderDeviceId,
        myDeviceId: myDeviceId);

    // Control payloads (unsend / receipts / reactions / …) ride inside the
    // encrypted body. They are never rendered — act on them and drop them.
    final control = MessageControl.tryDecode(wireBody);
    if (control != null) {
      // Inside the group, this control proves convergence and means nothing more.
      // Over ratchet it is a peer that can't use our group asking for a new one,
      // and it may be the only signal we ever get.
      if (control.isReestablish &&
          env.envelopeType == wire.EnvelopeType.textLegacy) {
        _onRebuildRequested?.call(env, myDeviceId);
      }
      if (!fromBlockedPeer || !BlockedPeerGate.addsContent(control)) {
        await _controlReceiver.applyControl(
            convoId, control, env.senderDeviceId, myDeviceId);
      }
      await _host.ack([env.envelopeId]);
      return;
    }

    // Call signaling (ring / SDP / ICE / hangup) rides inside the encrypted
    // body like a control message — never rendered. Hand it to the call layer.
    // Scheduled POST-LOCK (unawaited Future): the handler may send a reply,
    // which re-takes THIS conversation's lock — running it inline here (we're
    // inside the lock) would self-deadlock.
    final callSignal = CallSignal.tryDecode(wireBody);
    if (callSignal != null) {
      final handler = _callSignalHandler();
      if (handler != null && !fromBlockedPeer) {
        unawaited(
            Future(() => handler(convoId, callSignal, env.senderDeviceId)));
      }
      await _host.ack([env.envelopeId]);
      return;
    }

    // History backfill: a batch of past messages a sibling device re-encrypted
    // to this freshly-linked device. Honour it ONLY from one of our own devices
    // (a peer must not be able to inject fabricated history).
    final backfill = HistoryBackfill.tryDecode(wireBody);
    if (backfill != null) {
      if (await _host.isMyDeviceWarm(env.senderDeviceId, myDeviceId)) {
        await _applyHistoryBackfill(backfill);
      }
      await _host.ack([env.envelopeId]);
      return;
    }

    // Stickers shared between this account's devices. Never rendered.
    final stickerSync = StickerSyncPayload.tryDecode(wireBody);
    if (stickerSync != null) {
      await _applyStickerSync?.call(
          convoId, stickerSync, env.senderDeviceId, myDeviceId);
      await _host.ack([env.envelopeId]);
      return;
    }

    // Topic changes and message moves. Never rendered.
    final topicControl = TopicControl.tryDecode(wireBody);
    if (topicControl != null) {
      if (!fromBlockedPeer) {
        await _topics?.applyInbound(
            conversationId: convoId,
            control: topicControl,
            senderDeviceId: env.senderDeviceId,
            myDeviceId: myDeviceId);
      }
      await _host.ack([env.envelopeId]);
      return;
    }

    // A control from a newer app version: nothing to do, and never show it.
    if (UnknownControl.matches(wireBody)) {
      await _host.ack([env.envelopeId]);
      return;
    }

    // group_info is silent metadata, not a visible message: it carries the
    // group's name + full roster (which MLS doesn't transmit). Apply + drop.
    final sysEv = SystemEvent.tryDecode(wireBody);
    if (sysEv != null && sysEv.kind == SystemEventKind.groupInfo) {
      await _applyGroupInfo(convoId, env.senderDeviceId, sysEv);
      await _host.ack([env.envelopeId]);
      return;
    }

    // Detect _system JSON payloads and flag the message as a system event. The
    // body stays as the raw JSON; the UI parses it on display. Checked BEFORE
    // the media-descriptor branch (a system payload is never a descriptor).
    String body = wireBody;
    MessageKind kind = MessageKind.text;
    String? mediaId;
    List<int>? mediaKey;
    List<int>? mediaSha256;
    int? mediaSize;
    String? mediaMime;
    String? mediaFilename;
    List<int>? voiceWaveform;
    int? mediaDurationMs;
    if (SystemEvent.tryDecode(wireBody) != null) {
      kind = MessageKind.system;
      final joined = sysEv?.kind == SystemEventKind.memberJoined
          ? sysEv?.accountId
          : null;
      if (joined != null) await _onMemberJoined?.call(convoId, joined);
      final removedAccount = sysEv?.kind == SystemEventKind.memberRemoved
          ? sysEv?.accountId
          : null;
      if (removedAccount != null) {
        await _onMemberRemoved?.call(
            convoId, env.senderDeviceId, removedAccount);
      }
    } else if (MediaDescriptor.looksLikeDescriptor(wireBody)) {
      try {
        final newlineIdx = wireBody.indexOf('\n');
        final descriptorJson =
            newlineIdx < 0 ? wireBody : wireBody.substring(0, newlineIdx);
        final caption =
            newlineIdx < 0 ? '' : wireBody.substring(newlineIdx + 1);
        final descriptor = MediaDescriptor.fromJson(descriptorJson);
        kind = descriptor.kind;
        body = caption;
        mediaId = descriptor.mediaId;
        mediaKey = descriptor.key;
        mediaSha256 = descriptor.sha256;
        mediaSize = descriptor.sizeBytes;
        mediaMime = descriptor.mimeType;
        mediaFilename = descriptor.filename;
        voiceWaveform = descriptor.waveform;
        mediaDurationMs = descriptor.durationMs;
      } catch (_) {
        // Malformed descriptor — fall back to text rendering.
      }
    }

    // Idempotency: a lost-ack auto-resend carries the SAME client message id as
    // the original. If we already stored a message from this sender with this
    // cid, this is that duplicate — ack it (so the server stops re-delivering)
    // and drop it, rather than rendering the message twice. Only visible
    // messages reach here; control/receipt/backfill payloads returned above and
    // are idempotent on their own.
    // A copy of a message the user removed gets the same treatment, so the
    // sender stops resending it.
    final removed = await _deletedMessages?.contains(
            envelopeId: env.envelopeId,
            senderDeviceId: env.senderDeviceId,
            clientMsgId: clientMsgId) ??
        false;
    if (removed && clientMsgId == null) {
      await _host.ack([env.envelopeId]);
      return;
    }
    if (clientMsgId != null &&
        (removed ||
            await _host.db.hasMessageWithClientId(
                convoId, env.senderDeviceId, clientMsgId))) {
      await _host.ack([env.envelopeId]);
      // Answer again, or a sender whose first receipt was lost keeps resending.
      await _reconfirmDuplicate(env, myDeviceId, convoId, clientMsgId);
      return;
    }

    // `mine` covers self-sync: a copy of our own send relayed to one of this
    // account's other devices arrives with a different senderDeviceId. Warm the
    // own-device cache if it's cold so a receive-only linked device still
    // recognises a sibling device as ours.
    final mine = await _host.isMyDeviceWarm(env.senderDeviceId, myDeviceId);
    var message = ChatMessage(
      envelopeId: env.envelopeId,
      conversationId: convoId,
      senderDeviceId: env.senderDeviceId,
      clientMsgId: clientMsgId,
      body: body,
      serverTs: env.serverTs,
      expiresAt: viewOnce
          ? ViewOnceHeader.expiry(env.serverTs, msgExpiresAt)
          : msgExpiresAt,
      mine: mine,
      kind: kind,
      mediaId: mediaId,
      mediaKey: mediaKey,
      mediaSha256: mediaSha256,
      mediaSize: mediaSize,
      mediaMime: mediaMime,
      mediaFilename: mediaFilename,
      voiceWaveform: voiceWaveform,
      mediaDurationMs: mediaDurationMs,
      replyToEnvelopeId: replyRef?.storedId,
      replyToSender: replyRef?.sender,
      replyToPreview: replyRef?.preview,
      forwarded: forwarded,
      viewOnce: viewOnce,
    );
    if (fromBlockedPeer) {
      // Remembered, so a resend after an unblock does not bring it back.
      await _deletedMessages?.remember([message]);
      await _host.ack([env.envelopeId]);
      return;
    }
    final topics = _topics;
    if (topics != null) {
      final placed =
          await topics.place(convoId, message, topicId: topicId);
      if (placed == null) {
        // Sent into a topic that has since been deleted.
        await _host.ack([env.envelopeId]);
        return;
      }
      message = placed;
      if (!mine) await topics.noteArrival(convoId, message.topicId);
    }

    // Re-read the Conversation — it may have been mutated by a concurrent send
    // while decrypt was in flight. This is the lock-exclusive section.
    final existing = _host.conversation(convoId);
    if (existing == null) return; // convo was removed concurrently
    // The PEER's privacy header updates the conversation flags (1:1 only; skip
    // self-sync copies of our own sends — those carry OUR flags).
    final applyPriv = privHeader != null &&
        !mine &&
        existing.kind == ConversationKind.oneToOne;
    // In a blocked chat only our own devices' copies get this far; they leave
    // the chat archived and unread-free.
    final blocked = existing.blocked;
    final updated = existing.copyWith(
      messages: [...existing.messages, message],
      // A self-synced copy of our OWN sent message (`mine`, from a sibling
      // device) is not something the user has yet to read.
      unreadCount: blocked || mine
          ? existing.unreadCount
          : existing.unreadCount + 1,
      archived: blocked ? existing.archived : false,
      // Replying from our other device accepted the request there.
      pending: mine && existing.kind == ConversationKind.oneToOne
          ? false
          : null,
      peerBlocksScreenshots: applyPriv ? privHeader.blocksScreenshots : null,
      peerBlocksForwarding: applyPriv ? privHeader.blocksForwarding : null,
    );
    _host.setConversation(convoId, updated);
    // ONE commit for the pair, not two. On an encrypted store each commit pays
    // its own crypto + fsync, and this runs once per inbound envelope — so a
    // catchup drain was paying double for every message it appended.
    Future<void> write() =>
        _host.db.upsertConversationWithMessages(updated, [message]);
    final clock = _phaseClock;
    await (clock == null ? write() : clock.measure(ReceivePhase.persist, write));
    await _host.maybeTrim(convoId);
    _host.notifyHost();

    await _host.ack([env.envelopeId]);

    // Queue a "delivered" receipt back to the sender (1:1 visible content only).
    // The batcher sends it detached, AFTER this lock releases (sendControl
    // re-acquires the conversation lock), coalesced with the rest of a catch-up
    // drain into one receipt per conversation. Receipts are controls (dropped
    // on receipt), so they never trigger a receipt of their own.
    if (!message.mine &&
        !blocked &&
        updated.kind == ConversationKind.oneToOne &&
        kind != MessageKind.system) {
      // Both names: only the client id survives a fan-out or a resend, and older
      // senders match on the envelope id.
      _deliveredReceipts.add(convoId, [
        PendingDeliveredReceipt(
          envelopeId: env.envelopeId,
          clientMsgId: clientMsgId,
          serverTs: env.serverTs,
        ),
      ]);
    }

    // Raise a notification for the inbound message. The main isolate has to do
    // this because the message arrived over the still-live socket — the FCM
    // background isolate only runs when the server FCM-pushes an OFFLINE device,
    // and the socket is kept alive across backgrounding, so FCM never fires.
    // Same id as the FCM path (conversationId.hashCode), so the socket + FCM
    // routes can never double-notify. Suppressed ONLY when the user is actively
    // viewing this exact thread (foreground + this conversation open) — they
    // already see the message; every other case (background, chat list, another
    // chat) notifies. Skipped for our own / muted / blocked / system messages.
    // Also skipped for a CATCHUP/backlog envelope: those were already covered by
    // the FCM wakeup while the app was offline (or are unread the user is about
    // to see on open), so notifying again is the "tapped the push, app
    // reconnected, got pinged a second time for the same message" duplicate.
    // The web client has no OS sound, so it chimes itself — same rules as the
    // banner EXCEPT it also chimes while the thread is open (a message arriving
    // in the chat you're looking at is still worth a sound).
    if (!message.mine &&
        !blocked &&
        !updated.muted &&
        kind != MessageKind.system &&
        !_isCatchupEnvelope(env.envelopeId)) {
      _chime?.play();
    }
    final notifications = _notifications;
    final activelyViewing =
        _appInForeground() && _activeConversationId() == convoId;
    if (notifications != null &&
        !message.mine &&
        !blocked &&
        !updated.muted &&
        kind != MessageKind.system &&
        !activelyViewing &&
        !_isCatchupEnvelope(env.envelopeId)) {
      unawaited(notifications.show(
        id: convoId.hashCode,
        title: 'New message',
        body: 'Open Chat to read',
        conversationId: convoId,
      ));
    }
  }

  /// Re-confirms a message we already hold. Peer messages only: a self-synced copy
  /// of our own send has nobody to answer, and a blocked contact gets no receipts.
  Future<void> _reconfirmDuplicate(wire.Envelope env, String myDeviceId,
      String convoId, String clientMsgId) async {
    final convo = _host.conversation(convoId);
    if (convo == null ||
        convo.blocked ||
        convo.kind != ConversationKind.oneToOne ||
        await _host.isMyDeviceWarm(env.senderDeviceId, myDeviceId)) {
      return;
    }
    _deliveredReceipts.add(convoId, [
      PendingDeliveredReceipt(
        envelopeId: env.envelopeId,
        clientMsgId: clientMsgId,
        serverTs: env.serverTs,
      ),
    ]);
  }

  /// Stores a chunk of backfilled history from a sibling device. Each message
  /// keeps its ORIGINAL envelope id (the PK, REPLACE-on-conflict), serverTs (so
  /// it sorts into place), and `mine` attribution. No unread bump, no receipts:
  /// history, not new mail. Called inside the conversation lock (operates on
  /// live state directly).
  Future<void> _applyHistoryBackfill(HistoryBackfill backfill) async {
    final convoId = backfill.conversationId;
    final convo = _host.conversation(convoId);
    if (convo == null) return;
    final existingIds = {for (final m in convo.messages) m.envelopeId};
    // A sibling's copy of a message carries ITS envelope id, not ours, so match
    // on the sender's own message id too.
    final existingCids = {
      for (final m in convo.messages)
        if (m.clientMsgId != null) m.clientMsgId!,
    };
    final additions = <ChatMessage>[];
    for (final b in backfill.messages) {
      if (existingIds.contains(b.envelopeId)) continue;
      final cid = b.clientMsgId;
      if (cid != null && !existingCids.add(cid)) continue;
      if (await _deletedMessages?.contains(
              envelopeId: b.envelopeId,
              senderDeviceId: b.senderDeviceId,
              clientMsgId: cid) ??
          false) {
        continue;
      }
      existingIds.add(b.envelopeId);
      additions.add(ChatMessage(
        envelopeId: b.envelopeId,
        conversationId: convoId,
        senderDeviceId: b.senderDeviceId,
        body: b.body,
        serverTs:
            DateTime.fromMillisecondsSinceEpoch(b.serverTsMs, isUtc: true),
        mine: b.mine,
        kind: b.kind,
        mediaId: b.mediaId,
        mediaKey: b.mediaKey,
        mediaSha256: b.mediaSha256,
        mediaSize: b.mediaSize,
        mediaMime: b.mediaMime,
        mediaFilename: b.mediaFilename,
        voiceWaveform: b.voiceWaveform,
        mediaDurationMs: b.mediaDurationMs,
        replyToEnvelopeId: b.replyToEnvelopeId,
        replyToSender: b.replyToSender,
        replyToPreview: b.replyToPreview,
        forwarded: b.forwarded,
        clientMsgId: b.clientMsgId,
        placement: b.placement,
        expiresAt: b.expiresAtMs == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(b.expiresAtMs!, isUtc: true),
      ));
    }
    if (additions.isEmpty) return;
    await _host.db.upsertMessages(convoId, additions);
    final current = _host.conversation(convoId);
    if (current == null) return;
    final merged = [...current.messages, ...additions]
      ..sort((a, b) => a.serverTs.compareTo(b.serverTs));
    _host.setConversation(convoId, current.copyWith(messages: merged));
    _host.notifyHost();
  }
}
