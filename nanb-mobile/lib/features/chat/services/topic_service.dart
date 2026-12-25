import 'dart:async';
import 'dart:math';

import '../models/chat_message.dart';
import '../models/conversation.dart';
import '../models/conversation_kind.dart';
import '../models/field_version.dart';
import '../models/pending_placement.dart';
import '../models/reply_ref.dart';
import '../models/system_event.dart';
import '../models/topic.dart';
import '../models/topic_control.dart';
import '../models/topic_filter.dart';
import '../models/topic_placement.dart';
import '../models/topic_view.dart';
import 'control_target_resolver.dart';
import 'notifier_service_host.dart';
import 'topic_permissions.dart';
import 'topic_unread_service.dart';

/// Owns chat topics: creating, renaming, archiving and deleting them, moving
/// messages between them, and applying the same changes from other devices.
class TopicService {
  TopicService(
    this._host, {
    required Future<void> Function(String conversationId, ChatMessage message)
        deleteMessage,
    Future<void> Function(String conversationId, SystemEvent event)?
        appendSystemEvent,
    TopicUnreadService? unread,
    DateTime Function() now = DateTime.now,
  })  : _deleteMessage = deleteMessage,
        _appendSystemEvent = appendSystemEvent,
        unread = unread ?? TopicUnreadService(),
        _now = now;

  /// Per-topic unread counts.
  final TopicUnreadService unread;
  final Future<void> Function(String, SystemEvent)? _appendSystemEvent;

  static const maxNameLength = 40;

  /// More than a conversation ever keeps, so a delete sees the whole topic.
  static const _wholeTopic = 100000;

  final NotifierServiceHost _host;
  final Future<void> Function(String, ChatMessage) _deleteMessage;
  final DateTime Function() _now;

  /// Every known topic per conversation, deleted ones included.
  final Map<String, Map<String, Topic>> _topics = {};

  final Map<String, String> _viewed = {};

  /// When each unknown topic was last asked about, and each requester last
  /// answered, so a missing topic list is neither nagged for nor given away
  /// over and over.
  final Map<String, DateTime> _asked = {};
  final Map<String, DateTime> _answered = {};

  static const _askAgainAfter = Duration(minutes: 10);
  static const _answerAgainAfter = Duration(minutes: 1);
  final Map<String, TopicView> _lastViews = {};

  /// The view last open for a chat, until the app restarts.
  TopicView lastViewOf(String conversationId) =>
      _lastViews[conversationId] ?? const TopicView.all();

  /// Notes what a thread is showing.
  void showing(String conversationId, TopicView view) {
    _lastViews[conversationId] = view;
    setViewedTopic(conversationId, view.topicId);
  }

  /// Makes sure the next look at a chat shows a message just added to it from
  /// outside the thread (a share), which the view last open might filter out.
  void showNewMessage(String conversationId, String? topicId) {
    if (!lastViewOf(conversationId).includesTopic(topicId)) {
      _lastViews[conversationId] = const TopicView.all();
    }
  }

  /// Counts an arrived message towards its topic's badge. A chat without
  /// topics has no badges to keep.
  Future<void> noteArrival(String conversationId, String? topicId) async {
    if ((await _known(conversationId)).isEmpty) return;
    await unread.noteArrival(conversationId, topicId);
  }

  bool isDeleted(String conversationId, String topicId) =>
      _topics[conversationId]?[topicId]?.deleted ?? false;

  Future<int> messageCount(String conversationId, String topicId) async =>
      (await _messagesIn(conversationId, topicId)).length;

  Future<List<ChatMessage>> _messagesIn(
          String conversationId, String topicId) =>
      _host.db.loadMessages(conversationId,
          limit: _wholeTopic, topic: TopicFilter(topicId));

  /// The topic open on screen for a conversation (null: All or General).
  /// Messages composed while it is open are sent into it.
  void setViewedTopic(String conversationId, String? topicId) {
    if (topicId == null) {
      _viewed.remove(conversationId);
    } else {
      _viewed[conversationId] = topicId;
    }
  }

  /// Where a message being composed goes: the open topic, else the topic of the
  /// message it replies to, else General.
  String? topicForNewMessage(String conversationId, {String? replyToId}) {
    final viewed = _viewed[conversationId];
    if (viewed != null || replyToId == null) return viewed;
    // The send path passes `<envelopeId>[#<clientMsgId>]` (ReplyRef.storedId).
    final ref = ReplyRef.fromStored(replyToId, sender: '', preview: '');
    for (final m in _host.conversation(conversationId)?.messages ??
        const <ChatMessage>[]) {
      if (m.envelopeId == ref.envelopeId) return m.topicId;
    }
    return null;
  }

  /// The controls that bring a new device or member up to date with every
  /// topic of a conversation.
  Future<List<String>> snapshot(String conversationId) async => [
        for (final t in (await _known(conversationId)).values)
          t.deleted
              ? TopicDeleteControl(
                  topicId: t.id, clientMsgIds: const [], version: t.version)
                  .encode()
              : _upsertOf(t).encode(),
      ];

  /// The topics to show for a conversation, in name order. Archived ones are
  /// included; deleted ones are not. Empty until [load] or a change.
  List<Topic> topicsOf(String conversationId) =>
      (_topics[conversationId]?.values.where((t) => !t.deleted).toList() ?? [])
        ..sort((a, b) =>
            a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  /// Drops what is held for a conversation that has been deleted, so a chat
  /// started again with the same person does not show its old topics.
  void forget(String conversationId) {
    _topics.remove(conversationId);
    _lastViews.remove(conversationId);
    _viewed.remove(conversationId);
    _asked.removeWhere((key, _) => key.startsWith('$conversationId|'));
    _answered.removeWhere((key, _) => key.startsWith('$conversationId|'));
  }

  Future<void> load(String conversationId) async {
    await _known(conversationId);
    _host.notifyHost();
  }

  Future<Topic?> create(String conversationId, String name) async {
    final cleaned = _clean(name);
    final accountId = await _host.currentAccountId();
    if (cleaned == null || accountId == null) return null;
    final topic = Topic(
      id: _newId(),
      conversationId: conversationId,
      name: cleaned,
      createdByAccountId: accountId,
      version: await _nextVersion(null),
    );
    await _save(topic);
    _announce(conversationId, _upsertOf(topic));
    return topic;
  }

  Future<void> rename(
      String conversationId, String topicId, String name) async {
    final cleaned = _clean(name);
    if (cleaned == null) return;
    await _change(conversationId, topicId, (t) => t.copyWith(name: cleaned));
  }

  Future<void> setArchived(
          String conversationId, String topicId, bool archived) =>
      _change(
          conversationId, topicId, (t) => t.copyWith(archived: archived));

  Future<bool> canDelete(String conversationId, String topicId) async {
    final conversation = _host.conversation(conversationId);
    final topic = (await _known(conversationId))[topicId];
    final accountId = await _host.currentAccountId();
    if (conversation == null || topic == null || accountId == null) {
      return false;
    }
    final deviceId = await _host.selfDeviceId();
    if (!TopicPermissions.canDelete(conversation, topic,
        accountId: accountId, deviceId: deviceId)) {
      return false;
    }
    return TopicPermissions.canDeleteOthersMessages(conversation,
            deviceId: deviceId) ||
        (await _messagesIn(conversationId, topicId)).every((m) => m.mine);
  }

  /// Deletes a topic and its messages for everyone.
  Future<void> delete(String conversationId, String topicId) async {
    if (!await canDelete(conversationId, topicId)) return;
    final topic = (await _known(conversationId))[topicId]!;
    final version = await _nextVersion(topic.version);
    final ids = await _host.runLocked(
        conversationId, () => _deleteLocked(topic, version, const []));
    _announce(
        conversationId,
        TopicDeleteControl(
            topicId: topicId, clientMsgIds: ids, version: version));
  }

  /// Moves [messages] to a topic, or to General when [topicId] is null.
  /// Messages without a client id cannot be named to other devices, so they
  /// stay where they are.
  Future<void> move(String conversationId, List<ChatMessage> messages,
      String? topicId) async {
    final movable = messages
        .where((m) => m.clientMsgId != null && m.topicId != topicId)
        .toList();
    if (movable.isEmpty) return;
    var newest = movable.first.placement.version;
    for (final m in movable) {
      final version = m.placement.version;
      if (version != null && version.isNewerThan(newest)) newest = version;
    }
    final version = await _nextVersion(newest);
    await _host.runLocked(conversationId, () async {
      for (final m in movable) {
        await _store(conversationId,
            m.copyWith(placement: TopicPlacement(topicId, version)));
      }
      await _noteMove(conversationId, movable.length, topicId, byYou: true);
      _host.notifyHost();
    });
    _announce(
        conversationId,
        MessageMoveControl(
          topicId: topicId,
          clientMsgIds: [for (final m in movable) m.clientMsgId!],
          version: version,
        ));
  }

  /// Where a newly arrived [message] goes: the topic it was sent in, unless a
  /// move for it got here first. Null means its topic has been deleted and the
  /// message must be dropped. The caller holds the conversation lock.
  Future<ChatMessage?> place(String conversationId, ChatMessage message,
      {String? topicId}) async {
    final cid = message.clientMsgId;
    final pending = cid == null
        ? null
        : await _host.db.takePendingPlacement(conversationId, cid);
    final placement = pending?.placement ?? TopicPlacement(topicId);
    final topic = (await _known(conversationId))[placement.topicId];
    if (topic != null && topic.deleted) return null;
    if (topic == null) _askLater(conversationId, [placement.topicId]);
    return message.copyWith(placement: placement);
  }

  /// Asks for the chat's topic list if any of [topicIds] is one this device has
  /// no record of (a lost or never-received list would otherwise leave every
  /// message in it labelled just "Topic"). General (null) and known topics are
  /// skipped; a topic already asked about in the last few minutes is not asked
  /// about again; nothing is asked while the database is closed, when every
  /// topic would look unknown.
  Future<void> requestMissing(
      String conversationId, Iterable<String?> topicIds) async {
    if (!_host.db.isOpen) return;
    final known = await _known(conversationId);
    final now = _now();
    final missing = <String>{
      for (final id in topicIds)
        if (id != null && !known.containsKey(id)) id,
    }.where((id) {
      final asked = _asked['$conversationId|$id'];
      return asked == null || now.difference(asked) >= _askAgainAfter;
    }).toList();
    if (missing.isEmpty) return;
    for (final id in missing) {
      _asked['$conversationId|$id'] = now;
    }
    _announce(conversationId,
        TopicSyncRequestControl(await _nextVersion(null)));
  }

  /// [requestMissing] from inside a locked handler: sending waits for the
  /// conversation lock, so it is started once the handler has finished.
  void _askLater(String conversationId, Iterable<String?> topicIds) {
    unawaited(Future(() => requestMissing(conversationId, topicIds))
        .catchError((Object _) {}));
  }

  /// Sends our topics to whoever asked, at most once a minute each.
  Future<void> _answerRequest(
      String conversationId, String senderDeviceId, String myDeviceId) async {
    final key = '$conversationId|$senderDeviceId';
    final now = _now();
    final answered = _answered[key];
    if (answered != null && now.difference(answered) < _answerAgainAfter) {
      return;
    }
    final bodies = await snapshot(conversationId);
    if (bodies.isEmpty) return;
    _answered[key] = now;
    final own = await _host.isMyDeviceWarm(senderDeviceId, myDeviceId);
    unawaited(Future(() async {
      for (final body in bodies) {
        if (own) {
          await _host.sendSelfControl(conversationId, body);
        } else {
          await _host.sendControl(conversationId, body,
              toDeviceId: senderDeviceId);
        }
      }
    }));
  }

  /// Applies a change from another device. The caller holds the conversation
  /// lock.
  Future<void> applyInbound({
    required String conversationId,
    required TopicControl control,
    required String senderDeviceId,
    required String myDeviceId,
  }) async {
    switch (control) {
      case TopicUpsertControl():
        await _applyUpsert(conversationId, control);
      case TopicDeleteControl():
        await _applyDelete(
            conversationId, control, senderDeviceId, myDeviceId);
      case TopicSyncRequestControl():
        await _answerRequest(conversationId, senderDeviceId, myDeviceId);
      case MessageMoveControl():
        final moved = await _applyMove(conversationId, control);
        if (moved == 0) return;
        final byYou =
            await _host.isMyDeviceWarm(senderDeviceId, myDeviceId);
        await _noteMove(conversationId, moved, control.topicId,
            byYou: byYou,
            username:
                byYou ? null : _usernameOf(conversationId, senderDeviceId));
    }
  }

  Future<void> _applyUpsert(
      String conversationId, TopicUpsertControl control) async {
    final existing = (await _known(conversationId))[control.topicId];
    if (existing != null &&
        (existing.deleted || !control.version.isNewerThan(existing.version))) {
      return;
    }
    final name = _clean(control.name);
    if (name == null) return;
    await _save(Topic(
      id: control.topicId,
      conversationId: conversationId,
      name: name,
      createdByAccountId:
          existing?.createdByAccountId ?? control.createdByAccountId,
      archived: control.archived,
      version: control.version,
    ));
  }

  Future<void> _applyDelete(String conversationId, TopicDeleteControl control,
      String senderDeviceId, String myDeviceId) async {
    final conversation = _host.conversation(conversationId);
    if (conversation == null) return;
    final accountId =
        await _accountOf(conversationId, senderDeviceId, myDeviceId);
    // A delete can beat the topic itself here; the creator is then unknown, so
    // in a group only an admin is trusted.
    final topic = (await _known(conversationId))[control.topicId] ??
        Topic(
          id: control.topicId,
          conversationId: conversationId,
          name: '',
          createdByAccountId: '',
          version: control.version,
        );
    if (accountId == null ||
        !TopicPermissions.canDelete(conversation, topic,
            accountId: accountId, deviceId: senderDeviceId)) {
      return;
    }
    final anyAuthor = TopicPermissions.canDeleteOthersMessages(conversation,
        deviceId: senderDeviceId);
    final mine = accountId == await _host.currentAccountId();
    await _deleteLocked(topic, control.version, control.clientMsgIds,
        mayRemove: anyAuthor
            ? null
            : (m) => mine
                ? m.mine
                : !m.mine && _isDeviceOf(conversation, m, accountId));
  }

  static bool _isDeviceOf(
          Conversation conversation, ChatMessage message, String accountId) =>
      conversation.members.any((member) =>
          member.deviceId == message.senderDeviceId &&
          member.accountId == accountId);

  /// Returns how many messages here changed topic.
  Future<int> _applyMove(
      String conversationId, MessageMoveControl control) async {
    var moved = 0;
    final target = (await _known(conversationId))[control.topicId];
    if (target == null) _askLater(conversationId, [control.topicId]);
    for (final cid in control.clientMsgIds) {
      final message = await _find(conversationId, cid);
      if (message == null) {
        await _hold(conversationId, cid,
            TopicPlacement(control.topicId, control.version));
      } else if (control.version.isNewerThan(message.placement.version)) {
        if (target == null || !target.deleted) {
          if (message.topicId != control.topicId) moved++;
          await _store(
              conversationId,
              message.copyWith(
                  placement:
                      TopicPlacement(control.topicId, control.version)));
        } else if (!control.version.isNewerThan(target.version)) {
          // Moved there before the deletion reached the mover.
          await _deleteMessage(conversationId, message);
        }
      }
    }
    _host.notifyHost();
    return moved;
  }

  /// The in-chat line saying who moved how many messages where.
  Future<void> _noteMove(String conversationId, int count, String? topicId,
      {required bool byYou, String? username}) async {
    final topic = (await _known(conversationId))[topicId];
    await _appendSystemEvent?.call(
        conversationId,
        SystemEvent.messagesMoved(
          byYou: byYou,
          username: username,
          count: count,
          toName: topicId == null ? 'General' : topic?.name ?? 'a topic',
        ));
  }

  String? _usernameOf(String conversationId, String deviceId) {
    final conversation = _host.conversation(conversationId);
    if (conversation == null) return null;
    if (conversation.kind == ConversationKind.oneToOne) {
      return conversation.peerUsername;
    }
    for (final m in conversation.members) {
      if (m.deviceId == deviceId) return m.username;
    }
    return null;
  }

  /// Keeps the newest move for a message that isn't here yet.
  Future<void> _hold(String conversationId, String clientMsgId,
      TopicPlacement placement) async {
    final held =
        await _host.db.takePendingPlacement(conversationId, clientMsgId);
    final heldVersion = held?.placement.version;
    final keepHeld = heldVersion != null &&
        !placement.version!.isNewerThan(heldVersion);
    await _host.db.savePendingPlacement(PendingPlacement(
      conversationId: conversationId,
      clientMsgId: clientMsgId,
      placement: keepHeld ? held!.placement : placement,
    ));
  }

  /// Removes the topic's messages and leaves a tombstone. Messages that
  /// [mayRemove] refuses are kept, and those in the topic go to General.
  /// Returns the client ids of what was removed.
  Future<List<String>> _deleteLocked(
      Topic topic, FieldVersion version, List<String> alsoNamed,
      {bool Function(ChatMessage message)? mayRemove}) async {
    final conversationId = topic.conversationId;
    final doomed = <String, ChatMessage>{
      for (final m in await _messagesIn(conversationId, topic.id))
        m.envelopeId: m,
    };
    for (final cid in alsoNamed) {
      final message = await _find(conversationId, cid);
      // A move newer than the deletion took it somewhere safe.
      final moved = message?.placement.version;
      if (message != null && !(moved?.isNewerThan(version) ?? false)) {
        doomed[message.envelopeId] = message;
      }
    }
    await _save(topic.copyWith(deleted: true, version: version));
    await unread.forget(conversationId, topic.id);
    if (mayRemove != null) {
      for (final message in doomed.values.toList()) {
        if (mayRemove(message)) continue;
        doomed.remove(message.envelopeId);
        if (message.topicId != topic.id) continue;
        await _store(conversationId,
            message.copyWith(placement: TopicPlacement(null, version)));
      }
      _host.notifyHost();
    }
    for (final message in doomed.values) {
      await _deleteMessage(conversationId, message);
    }
    return [
      for (final m in doomed.values)
        if (m.clientMsgId != null) m.clientMsgId!,
    ];
  }

  Future<void> _change(String conversationId, String topicId,
      Topic Function(Topic topic) change) async {
    final topic = (await _known(conversationId))[topicId];
    if (topic == null || topic.deleted) return;
    final updated =
        change(topic).copyWith(version: await _nextVersion(topic.version));
    await _save(updated);
    _announce(conversationId, _upsertOf(updated));
  }

  /// The topics held for a conversation, read from disk once the database is
  /// open. Nothing is remembered while it is closed: that read is empty, and
  /// keeping it would hide every saved topic until the app restarts.
  Future<Map<String, Topic>> _known(String conversationId) async {
    final cached = _topics[conversationId];
    if (cached != null) return cached;
    final loaded = {
      for (final t in await _host.db.loadTopics(conversationId)) t.id: t,
    };
    if (!_host.db.isOpen) return loaded;
    return _topics[conversationId] ??= loaded;
  }

  Future<void> _save(Topic topic) async {
    (await _known(topic.conversationId))[topic.id] = topic;
    await _host.db.upsertTopic(topic);
    _host.notifyHost();
  }

  Future<ChatMessage?> _find(String conversationId, String clientMsgId) =>
      ControlTargetResolver(_host)
          .find(conversationId, envelopeId: '', clientMsgId: clientMsgId);

  Future<void> _store(String conversationId, ChatMessage message) async {
    final live = _host.conversation(conversationId);
    if (live != null) {
      _host.setConversation(
          conversationId,
          live.copyWith(messages: [
            for (final m in live.messages)
              if (m.envelopeId == message.envelopeId) message else m,
          ]));
    }
    await _host.db.upsertMessages(conversationId, [message]);
  }

  Future<String?> _accountOf(
      String conversationId, String deviceId, String myDeviceId) async {
    if (await _host.isMyDeviceWarm(deviceId, myDeviceId)) {
      return _host.currentAccountId();
    }
    final conversation = _host.conversation(conversationId);
    if (conversation == null) return null;
    if (conversation.kind == ConversationKind.oneToOne) {
      return conversation.peerAccountId;
    }
    for (final m in conversation.members) {
      if (m.deviceId == deviceId) return m.accountId;
    }
    return null;
  }

  /// Newer than [previous] even if this device's clock is behind.
  Future<FieldVersion> _nextVersion(FieldVersion? previous) async {
    final now = _now().millisecondsSinceEpoch;
    final floor = previous == null ? 0 : previous.timestampMs + 1;
    return FieldVersion(max(now, floor), await _host.selfDeviceId());
  }

  TopicUpsertControl _upsertOf(Topic t) => TopicUpsertControl(
        topicId: t.id,
        name: t.name,
        createdByAccountId: t.createdByAccountId,
        archived: t.archived,
        version: t.version,
      );

  /// To the other side (or the group) and to our own other devices.
  void _announce(String conversationId, TopicControl control) {
    final body = control.encode();
    unawaited(_host.sendControl(conversationId, body, allPeerDevices: true));
    unawaited(_host.sendSelfControl(conversationId, body));
  }

  static String? _clean(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return null;
    return trimmed.length > maxNameLength
        ? trimmed.substring(0, maxNameLength).trim()
        : trimmed;
  }

  static String _newId() {
    final random = Random.secure();
    return List.generate(
        16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }
}
