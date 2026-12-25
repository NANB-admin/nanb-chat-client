import 'package:nanb_chat/core/db/app_database.dart';
import 'package:nanb_chat/features/chat/models/chat_message.dart';
import 'package:nanb_chat/features/chat/models/conversation.dart';
import 'package:nanb_chat/features/chat/models/conversation_kind.dart';
import 'package:nanb_chat/features/chat/models/group_member.dart';
import 'package:nanb_chat/features/chat/services/notifier_service_host.dart';
import 'package:nanb_chat/features/chat/services/topic_service.dart';

const topicConvoId = 'convo-1';

GroupMember _member(String account, {bool admin = false, bool self = false}) =>
    GroupMember(
      accountId: account,
      username: account,
      deviceId: 'dev-$account',
      identityPubKey: const [1],
      x25519PubKey: const [2],
      isAdmin: admin,
      isSelf: self,
    );

/// A chat between `me` and `peer`, or a group of `me`, `peer` and `boss` (the
/// admin).
Conversation topicConvo({bool group = false}) => Conversation(
      id: topicConvoId,
      peerUsername: 'peer',
      peerAccountId: 'peer',
      peerDeviceId: 'dev-peer',
      peerIdentityPubKey: const [1],
      peerX25519PubKey: const [2],
      messages: const [],
      unreadCount: 0,
      kind: group ? ConversationKind.group : ConversationKind.oneToOne,
      members: group
          ? [
              _member('me', self: true),
              _member('peer'),
              _member('boss', admin: true),
            ]
          : const [],
    );

ChatMessage topicMessage(String id, {String by = 'peer'}) => ChatMessage(
      envelopeId: id,
      conversationId: topicConvoId,
      senderDeviceId: 'dev-$by',
      body: id,
      serverTs: DateTime.utc(2026, 1, 1),
      mine: by == 'me',
      clientMsgId: 'cid-$id',
    );

class TopicTestHost implements NotifierServiceHost {
  TopicTestHost({bool group = false}) : convo = topicConvo(group: group);

  Conversation convo;
  @override
  final AppDatabaseInMemory db = AppDatabaseInMemory();
  final sent = <String>[];
  final selfSent = <String>[];

  /// The device each control in [sent] was addressed to (null: everyone).
  final sentTo = <String?>[];

  /// What the service sees as the time. Tests move it forward.
  DateTime clock = DateTime.fromMillisecondsSinceEpoch(1000, isUtc: true);

  late final TopicService topics = TopicService(
    this,
    deleteMessage: (conversationId, message) async {
      convo = convo.copyWith(messages: [
        for (final m in convo.messages)
          if (m.envelopeId != message.envelopeId) m,
      ]);
      await db.deleteMessage(message.envelopeId);
    },
    now: () => clock,
  );

  /// Puts [messages] both on screen and on disk.
  Future<void> seed(List<ChatMessage> messages) async {
    await db.upsertConversation(convo);
    await db.upsertMessages(topicConvoId, messages);
    convo = convo.copyWith(messages: [...convo.messages, ...messages]);
  }

  /// The ids of the messages still stored, with the topic each is in.
  Future<Map<String, String?>> stored() async => {
        for (final m in await db.loadMessages(topicConvoId, limit: 100))
          m.envelopeId: m.topicId,
      };

  @override
  Conversation? conversation(String id) => id == convo.id ? convo : null;

  @override
  void setConversation(String id, Conversation conversation) =>
      convo = conversation;

  @override
  Future<T> runLocked<T>(String id, Future<T> Function() body) => body();

  @override
  void notifyHost() {}

  @override
  Future<void> sendControl(String conversationId, String body,
          {String? pushKind,
          String? toDeviceId,
          bool allPeerDevices = false}) async {
    sent.add(body);
    sentTo.add(toDeviceId);
  }

  @override
  Future<void> sendSelfControl(String conversationId, String body) async =>
      selfSent.add(body);

  @override
  Future<String?> currentAccountId() async => 'me';

  @override
  Future<String> selfDeviceId() async => 'dev-me';

  @override
  Future<bool> isMyDeviceWarm(String deviceId, String myDeviceId) async =>
      deviceId == myDeviceId;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}
