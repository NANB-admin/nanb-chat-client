import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nanb_chat/features/chat/models/topic_placement.dart';
import 'package:nanb_chat/features/chat/models/topic.dart';
import 'package:nanb_chat/features/chat/models/topic_control.dart';
import 'package:nanb_chat/features/chat/models/field_version.dart';
import 'package:nanb_chat/core/db/app_database.dart';
import 'package:nanb_chat/features/chat/services/topic_service.dart';
import 'package:nanb_chat/app/providers.dart';
import 'package:nanb_chat/app/router.dart';
import 'package:nanb_chat/app/theme.dart';
import 'package:nanb_chat/core/models/report_reason.dart';
import 'package:nanb_chat/core/models/jwt_session.dart';
import 'package:nanb_chat/core/network/connection_state.dart' as conn;
import 'package:nanb_chat/core/secure_storage/secure_storage.dart';
import 'package:nanb_chat/app/widgets/app_icon.dart';
import 'package:nanb_chat/features/chat/chat_thread_screen.dart';
import 'package:nanb_chat/features/chat/widgets/new_messages_divider.dart';
import 'package:nanb_chat/features/chat/widgets/topic_chip.dart';
import 'package:nanb_chat/features/chat/conversations_notifier.dart';
import 'package:nanb_chat/features/chat/models/chat_background_override.dart';
import 'package:nanb_chat/features/chat/models/chat_message.dart';
import 'package:nanb_chat/features/chat/media_pipeline.dart';
import 'package:nanb_chat/features/chat/models/conversation.dart';
import 'package:nanb_chat/features/chat/models/conversation_kind.dart';
import 'package:nanb_chat/features/chat/models/group_member.dart';
import 'package:nanb_chat/features/chat/models/message_kind.dart';
import 'package:nanb_chat/features/chat/models/system_event.dart';
import 'package:nanb_chat/features/chat/widgets/chat_atoms.dart';
import 'package:nanb_chat/features/chat/services/media_chunk_source.dart';
import 'package:nanb_chat/features/chat/widgets/chat_composer.dart';
import 'package:nanb_chat/features/onboarding/session_repository.dart';

// ---------------------------------------------------------------------------
// Fake notifier
// ---------------------------------------------------------------------------

class _FakeNotifier extends ChangeNotifier implements ConversationsNotifier {
  _FakeNotifier({
    required Conversation? conversation,
    bool hydrated = true,
    bool catchupSettled = true,
    conn.ConnectionState connectionState = conn.ConnectionState.connected,
  })  : _conversation = conversation,
        _hydrated = hydrated,
        _catchupSettled = catchupSettled,
        _connectionState = connectionState;

  final Conversation? _conversation;

  @override
  late final TopicService topics =
      TopicService(this, deleteMessage: (_, _) async {});

  @override
  final AppDatabaseInMemory db = AppDatabaseInMemory();

  /// Controls the screen asked to send, in call order.
  final List<String> sentControls = [];

  @override
  Future<void> sendControl(String conversationId, String body,
      {String? pushKind,
      String? toDeviceId,
      bool allPeerDevices = false}) async {
    sentControls.add(body);
  }

  @override
  Future<void> sendSelfControl(String conversationId, String body,
      {String pushKind = 'silent'}) async {}

  @override
  Future<String> selfDeviceId() async => 'dev-me';

  @override
  Conversation? conversation(String id) => _conversation;

  @override
  void notifyHost() => notifyListeners();

  final bool _hydrated;
  final bool _catchupSettled;
  final conn.ConnectionState _connectionState;

  @override
  conn.ConnectionState get connectionState => _connectionState;

  /// Sources handed to [sendLargeVideo], in call order.
  final List<MediaChunkSource> largeVideoSources = [];

  @override
  Future<void> sendLargeVideo({
    required String conversationId,
    required String myDeviceId,
    required MediaChunkSource source,
    required String mimeType,
    String caption = '',
    bool viewOnce = false,
    bool forwarded = false,
  }) async {
    largeVideoSources.add(source);
  }

  /// No stalled start-up phase in tests, so the banner renders its plain
  /// label. Non-nullable, so the Mock's null default would throw.
  @override
  String get slowConnectPhases => '';

  /// Nothing failed to drain in tests, so the banner shows its plain label.
  /// Non-nullable, so the Mock's null default would throw.
  @override
  String get catchupDiagnostic => '';


  /// Read by the message menu. Non-nullable, so the Mock's null would throw.
  @override
  String get myAccountId => 'acct-me';

  @override
  bool get hydrated => _hydrated;

  @override
  bool get catchupSettled => _catchupSettled;

  @override
  Conversation? byId(String id) => _conversation;

  @override
  List<Conversation> get conversations {
    final c = _conversation;
    return c == null ? [] : [c];
  }

  @override
  void markRead(String conversationId) {}

  @override
  bool get appInForeground => true;

  @override
  ChatBackgroundOverride backgroundOverrideOf(String conversationId) =>
      const ChatBackgroundOverride.useDefault();

  @override
  void setOpenConversation(String? conversationId) {}

  /// Counts how many times the screen drove `connect()` on this instance.
  int connectCalls = 0;

  @override
  Future<void> connect() async {
    connectCalls++;
  }

  final List<String> acceptedRequests = [];
  final List<String> rejectedRequests = [];
  final List<({String id, ReportReason reason, bool alsoBlock})> reports = [];
  bool reportFails = false;

  @override
  Future<void> reportUser(
    String conversationId, {
    required ReportReason reason,
    String? note,
    bool alsoBlock = true,
  }) async {
    if (reportFails) throw Exception('network down');
    reports.add((id: conversationId, reason: reason, alsoBlock: alsoBlock));
  }

  @override
  Future<void> acceptMessageRequest(String conversationId) async {
    acceptedRequests.add(conversationId);
  }

  @override
  Future<void> rejectMessageRequest(String conversationId) async {
    rejectedRequests.add(conversationId);
  }

  @override
  String displayNameFor(Conversation c) => c.groupName ?? c.peerUsername;

  @override
  Future<void> refreshPeerProfile(String conversationId) async {}

  @override
  Future<void> warmUpMlsMigration(String conversationId) async {}

  @override
  bool isPeerTyping(String conversationId) => false;

  @override
  void sendTyping(String conversationId, bool isTyping) {}

  @override
  MediaDescriptor? peerAvatarDescriptor(Conversation c) => null;

  // The thread top bar asks this to decide whether to show the call button.
  @override
  bool isCallable(String conversationId) => false;

  @override
  bool isGroupCallable(String conversationId) => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

const _kConversationId = 'group:test-uuid';

GroupMember _member({
  required String username,
  required String deviceId,
  bool isSelf = false,
}) =>
    GroupMember(
      accountId: 'acct-$username',
      username: username,
      deviceId: deviceId,
      identityPubKey: const [],
      x25519PubKey: const [],
      isAdmin: false,
      isSelf: isSelf,
    );

ChatMessage _systemMsg({
  required String body,
  DateTime? ts,
}) =>
    ChatMessage(
      envelopeId: 'env-system',
      conversationId: _kConversationId,
      senderDeviceId: 'server',
      body: body,
      serverTs: ts ?? DateTime(2026, 1, 1, 10, 0),
      mine: false,
      kind: MessageKind.system,
    );

ChatMessage _textMsg({
  required String senderDeviceId,
  required String body,
  bool mine = false,
  String? envelopeId,
  DateTime? ts,
}) =>
    ChatMessage(
      envelopeId: envelopeId ?? 'env-$senderDeviceId-${body.hashCode}',
      conversationId: _kConversationId,
      senderDeviceId: senderDeviceId,
      body: body,
      serverTs: ts ?? DateTime(2026, 1, 1, 10, 0),
      mine: mine,
      kind: MessageKind.text,
    );

ChatMessage _fileMsg({
  required MessageDeliveryStatus status,
  bool mine = true,
}) =>
    ChatMessage(
      envelopeId: 'env-file-1',
      conversationId: '1to1:me:bob',
      senderDeviceId: mine ? 'dev-me' : 'dev-bob',
      body: '',
      serverTs: DateTime(2026, 1, 1, 10, 0),
      mine: mine,
      kind: MessageKind.file,
      deliveryStatus: status,
      mediaFilename: 'report.pdf',
      mediaSize: 2048,
      mediaMime: 'application/pdf',
    );

Conversation _groupConv({
  String groupName = 'Atlas',
  List<GroupMember> members = const [],
  List<ChatMessage> messages = const [],
}) =>
    Conversation(
      id: _kConversationId,
      peerUsername: '',
      peerAccountId: '',
      peerDeviceId: '',
      peerIdentityPubKey: const [],
      messages: messages,
      unreadCount: 0,
      kind: ConversationKind.group,
      groupName: groupName,
      members: members,
    );

Conversation _oneToOneConv({
  List<ChatMessage> messages = const [],
  bool pending = false,
  bool hasMoreOlderMessages = false,
  int unreadCount = 0,
}) =>
    Conversation(
      id: '1to1:me:bob',
      peerUsername: '@bob',
      peerAccountId: 'acct-bob',
      peerDeviceId: 'dev-bob',
      peerIdentityPubKey: const [],
      messages: messages,
      unreadCount: unreadCount,
      kind: ConversationKind.oneToOne,
      pending: pending,
      hasMoreOlderMessages: hasMoreOlderMessages,
    );

Widget _buildHarness(
  Conversation conv, {
  _FakeNotifier? notifier,
  SessionRepository? sessions,
}) {
  final fake = notifier ?? _FakeNotifier(conversation: conv);

  final router = GoRouter(
    routes: [
      GoRoute(
        path: Routes.chat,
        builder: (context, state) => ChatThreadScreen(
          conversationId: state.pathParameters['conversationId'] ?? '',
        ),
      ),
      GoRoute(
        path: '/away',
        builder: (context, state) => const Scaffold(body: Text('Away')),
      ),
      GoRoute(
        path: Routes.groupInfo,
        builder: (context, state) => const Scaffold(body: Text('GroupInfo')),
      ),
      GoRoute(
        path: Routes.contactProfile,
        builder: (context, state) =>
            const Scaffold(body: Text('ContactProfile')),
      ),
    ],
    initialLocation: Routes.chat.replaceFirst(':conversationId', conv.id),
  );

  return ProviderScope(
    overrides: [
      conversationsProvider.overrideWith((ref) => fake),
      if (sessions != null) sessionRepositoryProvider.overrideWithValue(sessions),
    ],
    child: MaterialApp.router(
      theme: buildLightTheme(),
      routerConfig: router,
    ),
  );
}

/// Pumps (letting real async such as file IO progress) until [finder] matches.
Future<void> _pumpUntilFound(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 40 && finder.evaluate().isEmpty; i++) {
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.pumpAndSettle();
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

Finder _tick(String name) =>
    find.byWidgetPredicate((w) => w is AppIcon && w.name == name);

void main() {
  group('ChatThreadScreen media delivery ticks', () {
    // Regression: media bubbles (image/voice/video/file) used to render NO
    // status tick — only the text bubble did — so delivery/read receipts on
    // attachments were invisible even though the model status updated.
    testWidgets('a delivered outgoing file shows the delivered tick',
        (tester) async {
      final conv = _oneToOneConv(
        messages: [_fileMsg(status: MessageDeliveryStatus.delivered)],
      );
      await tester.pumpWidget(_buildHarness(conv));
      await tester.pump();
      expect(_tick('tick_delivered'), findsOneWidget);
    });

    testWidgets('a sent (not yet delivered) outgoing file shows a single check',
        (tester) async {
      final conv = _oneToOneConv(
        messages: [_fileMsg(status: MessageDeliveryStatus.sent)],
      );
      await tester.pumpWidget(_buildHarness(conv));
      await tester.pump();
      expect(_tick('tick_sent'), findsOneWidget);
      expect(_tick('tick_delivered'), findsNothing);
    });

    testWidgets('a chat opened with unread messages keeps the divider after '
        'they are read', (tester) async {
      final conv = _oneToOneConv(
        unreadCount: 1,
        messages: [
          _fileMsg(status: MessageDeliveryStatus.delivered, mine: false),
        ],
      );
      await tester.pumpWidget(_buildHarness(conv));
      await tester.pumpAndSettle();
      expect(find.byType(NewMessagesDivider), findsOneWidget);
    });

    testWidgets('an incoming file shows no delivery tick', (tester) async {
      final conv = _oneToOneConv(
        messages: [
          _fileMsg(status: MessageDeliveryStatus.delivered, mine: false),
        ],
      );
      await tester.pumpWidget(_buildHarness(conv));
      await tester.pump();
      expect(_tick('tick_delivered'), findsNothing);
    });
  });

  group('ChatThreadScreen message requests', () {
    testWidgets('pending 1:1 shows Accept/Reject bar instead of composer',
        (tester) async {
      final conv = _oneToOneConv(pending: true);
      final fake = _FakeNotifier(conversation: conv);

      await tester.pumpWidget(_buildHarness(conv, notifier: fake));
      await tester.pump();

      expect(find.byType(ChatComposer), findsNothing);
      expect(find.text('@bob wants to message you'), findsOneWidget);
      expect(find.text('Accept'), findsOneWidget);
      expect(find.text('Reject'), findsOneWidget);

      await tester.tap(find.text('Accept'));
      await tester.pump();
      expect(fake.acceptedRequests, equals(['1to1:me:bob']));
    });

    testWidgets('pending 1:1 offers a Report option next to Accept/Reject',
        (tester) async {
      final conv = _oneToOneConv(pending: true);

      await tester.pumpWidget(_buildHarness(conv));
      await tester.pump();

      expect(find.text('Report'), findsOneWidget);
    });

    Future<_FakeNotifier> reportFromRequestBar(
      WidgetTester tester, {
      bool fail = false,
    }) async {
      final conv = _oneToOneConv(pending: true);
      final fake = _FakeNotifier(conversation: conv)..reportFails = fail;
      await tester.pumpWidget(_buildHarness(conv, notifier: fake));
      await tester.pump();
      await tester.tap(find.text('Report'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Spam'));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('report-submit')));
      await tester.pumpAndSettle();
      return fake;
    }

    testWidgets('Report from a message request submits the chosen reason',
        (tester) async {
      final fake = await reportFromRequestBar(tester);

      expect(fake.reports.single.reason, ReportReason.spam);
    });

    testWidgets('Report from a message request also rejects it',
        (tester) async {
      final fake = await reportFromRequestBar(tester);

      expect(fake.rejectedRequests, equals(['1to1:me:bob']));
    });

    testWidgets('reporting a request does not ask to block separately',
        (tester) async {
      final conv = _oneToOneConv(pending: true);
      await tester.pumpWidget(_buildHarness(conv));
      await tester.pump();

      await tester.tap(find.text('Report'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('report-also-block')), findsNothing);
    });

    testWidgets('a failed report leaves the request pending (not rejected)',
        (tester) async {
      final fake = await reportFromRequestBar(tester, fail: true);

      expect(fake.rejectedRequests, isEmpty);
    });

    testWidgets('non-pending 1:1 shows the composer, no request bar',
        (tester) async {
      final conv = _oneToOneConv();

      await tester.pumpWidget(_buildHarness(conv));
      await tester.pump();

      expect(find.byType(ChatComposer), findsOneWidget);
      expect(find.text('Accept'), findsNothing);
      expect(find.text('Reject'), findsNothing);
    });
  });

  group('ChatThreadScreen drafts', () {
    String composerText(WidgetTester tester) =>
        tester.widget<TextField>(find.byType(TextField)).controller!.text;

    Future<void> leaveAndReturn(WidgetTester tester, Conversation conv) async {
      final router = GoRouter.of(tester.element(find.byType(ChatThreadScreen)));
      router.go('/away');
      await tester.pumpAndSettle();
      router.go(Routes.chat.replaceFirst(':conversationId', conv.id));
      await tester.pumpAndSettle();
    }

    testWidgets('typed text is still there after leaving and coming back',
        (tester) async {
      final conv = _oneToOneConv();
      await tester.pumpWidget(_buildHarness(conv));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'half typed');

      await leaveAndReturn(tester, conv);

      expect(composerText(tester), 'half typed');
    });

    testWidgets('a draft that was cleared is not brought back',
        (tester) async {
      final conv = _oneToOneConv();
      await tester.pumpWidget(_buildHarness(conv));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'half typed');
      await tester.enterText(find.byType(TextField), '');

      await leaveAndReturn(tester, conv);

      expect(composerText(tester), '');
    });

    testWidgets('typed text stays when switching topic view', (tester) async {
      final conv = _oneToOneConv();
      await tester.pumpWidget(_buildHarness(conv));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'half typed');

      await tester.tap(find.text('General'));
      await tester.pumpAndSettle();

      expect(composerText(tester), 'half typed');
    });
  });

  group('ChatThreadScreen reply focus', () {
    Future<void> pumpThreadWithMessage(WidgetTester tester) async {
      final conv = _oneToOneConv(messages: [
        _textMsg(senderDeviceId: 'dev-bob', body: 'see you there'),
      ]);
      await tester.pumpWidget(_buildHarness(conv));
      await tester.pumpAndSettle();
    }

    bool composerHasFocus(WidgetTester tester) =>
        tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus;

    testWidgets('swiping a message to reply focuses the composer',
        (tester) async {
      await pumpThreadWithMessage(tester);

      await tester.drag(find.text('see you there'), const Offset(400, 0));
      await tester.pumpAndSettle();

      expect(composerHasFocus(tester), isTrue);
    });

    testWidgets('choosing Reply from the message menu focuses the composer',
        (tester) async {
      await pumpThreadWithMessage(tester);

      await tester.longPress(find.text('see you there'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reply'));
      await tester.pumpAndSettle();

      expect(composerHasFocus(tester), isTrue);
    });

    testWidgets('replying brings back a keyboard dismissed while focused',
        (tester) async {
      await pumpThreadWithMessage(tester);
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      tester.testTextInput.hide();

      await tester.drag(find.text('see you there'), const Offset(400, 0));
      await tester.pumpAndSettle();

      expect(tester.testTextInput.isVisible, isTrue);
    });
  });

  group('topics', () {
    ChatMessage topicMsg(String id, {String? topicId, String? replyTo}) =>
        ChatMessage(
          envelopeId: id,
          conversationId: '1to1:me:bob',
          senderDeviceId: 'dev-bob',
          body: 'body $id',
          serverTs: DateTime.utc(2026, 1, 1),
          mine: false,
          clientMsgId: 'cid-$id',
          placement: TopicPlacement(topicId),
          replyToEnvelopeId: replyTo,
          replyToSender: replyTo == null ? null : '@bob',
          replyToPreview: replyTo == null ? null : 'quoted',
        );

    Future<void> pumpWithTopic(
        WidgetTester tester, List<ChatMessage> messages) async {
      final conv = _oneToOneConv(messages: messages);
      final notifier = _FakeNotifier(conversation: conv);
      await notifier.db.open(masterKeyHex: 'unused');
      await notifier.db.upsertTopic(const Topic(
          id: 't1',
          conversationId: '1to1:me:bob',
          name: 'Trip',
          createdByAccountId: 'me',
          version: FieldVersion(1, 'dev-me')));
      await tester.pumpWidget(_buildHarness(conv, notifier: notifier));
      await tester.pumpAndSettle();
    }

    final mixed = [topicMsg('a'), topicMsg('b', topicId: 't1')];

    testWidgets('All shows messages from every topic', (tester) async {
      await pumpWithTopic(tester, mixed);

      expect(find.textContaining('body '), findsNWidgets(2));
    });

    testWidgets('All labels a message with its topic', (tester) async {
      await pumpWithTopic(tester, mixed);

      expect(find.text('# Trip'), findsOneWidget);
    });

    testWidgets('General shows only messages without a topic', (tester) async {
      await pumpWithTopic(tester, mixed);

      await tester.tap(find.widgetWithText(TopicChip, 'General'));
      await tester.pumpAndSettle();

      expect(find.text('body b'), findsNothing);
    });

    testWidgets('a topic shows only its messages', (tester) async {
      await pumpWithTopic(tester, mixed);

      await tester.tap(find.widgetWithText(TopicChip, 'Trip'));
      await tester.pumpAndSettle();

      expect(find.text('body a'), findsNothing);
    });

    testWidgets('a quote names the topic its original is in', (tester) async {
      await pumpWithTopic(tester,
          [topicMsg('a', topicId: 't1'), topicMsg('b', replyTo: 'a')]);

      expect(find.textContaining('@bob · in Trip'), findsOneWidget);
    });

    testWidgets('opening a chat with a message in an unknown topic asks for '
        'the topic list', (tester) async {
      final conv = _oneToOneConv(messages: [topicMsg('a', topicId: 't9')]);
      final notifier = _FakeNotifier(conversation: conv);
      await notifier.db.open(masterKeyHex: 'unused');
      await tester.pumpWidget(_buildHarness(conv, notifier: notifier));
      await tester.pumpAndSettle();

      expect(TopicControl.tryDecode(notifier.sentControls.single),
          isA<TopicSyncRequestControl>());
    });

    testWidgets('a message offers to be moved', (tester) async {
      await pumpWithTopic(tester, mixed);

      await tester.longPress(find.text('body a'));
      await tester.pumpAndSettle();

      expect(find.text('Move to topic'), findsOneWidget);
    });
  });

  group('ChatThreadScreen', () {
    testWidgets(
        'group thread renders SystemLine for kind=system messages',
        (tester) async {
      final systemBody = SystemEvent.memberJoined(
        accountId: 'acct-lin',
        username: '@lin',
        epoch: 2,
      ).toJsonString();

      final conv = _groupConv(
        members: [_member(username: '@lin', deviceId: 'dev-lin')],
        messages: [_systemMsg(body: systemBody)],
      );

      await tester.pumpWidget(_buildHarness(conv));
      await tester.pump();

      expect(find.byType(SystemLine), findsOneWidget);
      expect(find.textContaining('joined the group'), findsOneWidget);
    });

    testWidgets(
        'group thread shows sender label above non-self bubble',
        (tester) async {
      final conv = _groupConv(
        members: [_member(username: '@lin', deviceId: 'dev-lin')],
        messages: [
          _textMsg(senderDeviceId: 'dev-lin', body: 'hello'),
        ],
      );

      await tester.pumpWidget(_buildHarness(conv));
      await tester.pump();

      expect(find.text('@lin'), findsOneWidget);
    });

    testWidgets(
        'group thread suppresses label on consecutive same-sender bubbles',
        (tester) async {
      final ts = DateTime(2026, 1, 1, 10, 0);
      final conv = _groupConv(
        members: [_member(username: '@ada', deviceId: 'dev-ada')],
        messages: [
          _textMsg(
            senderDeviceId: 'dev-ada',
            body: 'msg 1',
            envelopeId: 'env-1',
            ts: ts,
          ),
          _textMsg(
            senderDeviceId: 'dev-ada',
            body: 'msg 2',
            envelopeId: 'env-2',
            ts: ts.add(const Duration(minutes: 1)),
          ),
          _textMsg(
            senderDeviceId: 'dev-ada',
            body: 'msg 3',
            envelopeId: 'env-3',
            ts: ts.add(const Duration(minutes: 2)),
          ),
        ],
      );

      await tester.pumpWidget(_buildHarness(conv));
      await tester.pump();

      // Label appears only once — at the first message of the run.
      expect(find.text('@ada'), findsOneWidget);
    });

    testWidgets(
        'load-older spinner sits at the top (oldest end), above all messages',
        (tester) async {
      // Regression: the sentinel was appended to a list rendered via
      // `widgets.reversed` into a `reverse: true` ListView, which pinned it to
      // the BOTTOM (below the newest message) where the prefetch never fires —
      // an endless spinner under the latest bubble. It must render at the top.
      final conv = _oneToOneConv(
        hasMoreOlderMessages: true,
        messages: [
          _textMsg(
            senderDeviceId: 'dev-bob',
            body: 'older message',
            envelopeId: 'env-old',
            ts: DateTime(2026, 1, 1, 10, 0),
          ),
          _textMsg(
            senderDeviceId: 'dev-bob',
            body: 'newer message',
            envelopeId: 'env-new',
            ts: DateTime(2026, 1, 1, 10, 5),
          ),
        ],
      );

      await tester.pumpWidget(_buildHarness(conv));
      await tester.pump();

      final spinnerY =
          tester.getCenter(find.byType(CircularProgressIndicator)).dy;
      final olderY = tester.getCenter(find.text('older message')).dy;
      final newerY = tester.getCenter(find.text('newer message')).dy;

      // reverse:true → newest at the bottom (largest dy). The "load older" cue
      // must sit above EVERY message (smallest dy), not under the newest one.
      expect(spinnerY, lessThan(olderY));
      expect(olderY, lessThan(newerY));
    });

    testWidgets(
        '1:1 thread does not show sender labels',
        (tester) async {
      // In a 1:1 thread, senderLabel is always null (isGroup=false). If the
      // screen incorrectly passed a label, it would fall back to the
      // senderDeviceId 'dev-bob' since members is empty. We assert that
      // 'dev-bob' never appears as rendered text.
      final conv = _oneToOneConv(
        messages: [
          _textMsg(
            senderDeviceId: 'dev-bob',
            body: 'hello from bob',
          ),
        ],
      );

      await tester.pumpWidget(_buildHarness(conv));
      await tester.pump();

      expect(find.text('dev-bob'), findsNothing);
    });

    testWidgets(
        'composer is replaced with read-only banner when user was removed from group',
        (tester) async {
      // Empty members list = user was removed (Task 12 clears members on self-removed).
      final conv = _groupConv(members: const [], messages: const []);

      await tester.pumpWidget(_buildHarness(conv));
      await tester.pump();

      expect(find.text('You were removed from this group'), findsOneWidget);
      expect(find.byType(ChatComposer), findsNothing);
    });

    testWidgets(
        'group thread top bar shows "{groupName} · {N} members"',
        (tester) async {
      final conv = _groupConv(
        groupName: 'Atlas',
        members: [
          _member(username: '@a', deviceId: 'dev-a', isSelf: true),
          _member(username: '@b', deviceId: 'dev-b'),
          _member(username: '@c', deviceId: 'dev-c'),
        ],
        messages: const [],
      );

      await tester.pumpWidget(_buildHarness(conv));
      await tester.pump();

      expect(find.textContaining('Atlas'), findsOneWidget);
      expect(find.textContaining('3 members'), findsOneWidget);
    });
  });

  group('ChatThreadScreen null-conversation state', () {
    // A thread can be deep-linked (e.g. from a notification tap) before the
    // notifier has hydrated from disk, so byId is transiently null. During that
    // window we want a loader, not the misleading "no such conversation" text.
    Widget nullConvHarness(_FakeNotifier fake) {
      final router = GoRouter(
        routes: [
          GoRoute(
            path: Routes.chat,
            builder: (context, state) => ChatThreadScreen(
              conversationId: state.pathParameters['conversationId'] ?? '',
            ),
          ),
        ],
        initialLocation: Routes.chat.replaceFirst(':conversationId', 'absent'),
      );
      return ProviderScope(
        overrides: [conversationsProvider.overrideWith((ref) => fake)],
        child: MaterialApp.router(
          theme: buildLightTheme(),
          routerConfig: router,
        ),
      );
    }

    testWidgets('shows a loader (not the empty message) before hydration',
        (tester) async {
      final fake = _FakeNotifier(
        conversation: null,
        hydrated: false,
        connectionState: conn.ConnectionState.connecting,
      );

      await tester.pumpWidget(nullConvHarness(fake));
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.textContaining('has not started yet'), findsNothing);
    });

    testWidgets('shows a loader while connecting even once hydrated',
        (tester) async {
      final fake = _FakeNotifier(
        conversation: null,
        hydrated: true,
        connectionState: conn.ConnectionState.reconnecting,
      );

      await tester.pumpWidget(nullConvHarness(fake));
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.textContaining('has not started yet'), findsNothing);
    });

    testWidgets(
        'shows a loader when connected but the first catchup has not settled',
        (tester) async {
      // The gap a notification tap to a brand-new conversation hits: hydrated
      // and online, but the pushed conversation has not been delivered by
      // catchup yet, so byId is still null for a perfectly valid thread.
      final fake = _FakeNotifier(
        conversation: null,
        hydrated: true,
        connectionState: conn.ConnectionState.connected,
        catchupSettled: false,
      );

      await tester.pumpWidget(nullConvHarness(fake));
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.textContaining('has not started yet'), findsNothing);
    });

    testWidgets(
        'falls back to the empty message once hydrated, online, and caught up',
        (tester) async {
      final fake = _FakeNotifier(
        conversation: null,
        hydrated: true,
        connectionState: conn.ConnectionState.connected,
        catchupSettled: true,
      );

      await tester.pumpWidget(nullConvHarness(fake));
      await tester.pump();

      expect(find.textContaining('has not started yet'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets(
        'deep-linked thread drives connect() so a fresh notifier hydrates',
        (tester) async {
      // Regression: a thread reached by a notification tap is a top-level route
      // with the chat list (the usual connect() driver) NOT mounted. If the
      // notifier is fresh/un-hydrated — e.g. just rebuilt by a built-in-Tor
      // restart on resume — nothing would connect it and the loader spins
      // forever. The thread must connect it itself.
      final fake = _FakeNotifier(
        conversation: null,
        hydrated: false,
        connectionState: conn.ConnectionState.connecting,
      );

      await tester.pumpWidget(nullConvHarness(fake));
      await tester.pump(); // let the post-build microtask run

      expect(fake.connectCalls, 1);
    });

    testWidgets(
        'connect() is driven once per instance, not on every rebuild',
        (tester) async {
      final fake = _FakeNotifier(
        conversation: null,
        hydrated: false,
        connectionState: conn.ConnectionState.connecting,
      );

      await tester.pumpWidget(nullConvHarness(fake));
      await tester.pump();
      expect(fake.connectCalls, 1);

      // A rebuild of the SAME instance (e.g. a connection-state pulse) must not
      // re-drive connect() — the identical-instance guard holds.
      fake.notifyListeners();
      await tester.pump();
      expect(fake.connectCalls, 1);
    });

    testWidgets('the loader names the reconnect while the socket is down',
        (tester) async {
      final fake = _FakeNotifier(
        conversation: null,
        hydrated: true,
        connectionState: conn.ConnectionState.reconnecting,
      );

      await tester.pumpWidget(nullConvHarness(fake));
      await tester.pump();

      // A proper message, not a bare spinner. (Tor is off in this harness, so
      // it's the plain wording, not "over Tor".)
      expect(find.textContaining('Reconnecting'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('the loader says "loading" once connected but not caught up',
        (tester) async {
      final fake = _FakeNotifier(
        conversation: null,
        hydrated: true,
        connectionState: conn.ConnectionState.connected,
        catchupSettled: false,
      );

      await tester.pumpWidget(nullConvHarness(fake));
      await tester.pump();

      expect(find.textContaining('Loading conversation'), findsOneWidget);
    });
  });

  group('ChatThreadScreen video attach', () {
    const pickerChannel = MethodChannel('plugins.flutter.io/image_picker');
    late Directory tmp;

    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      tmp = Directory.systemTemp.createTempSync('nanb_video_pick');
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pickerChannel, null);
      tmp.deleteSync(recursive: true);
    });

    /// A sparse file of [bytes] length, so a >100 MB "video" costs no real IO.
    String sparseVideo(int bytes) {
      final f = File('${tmp.path}/big.mp4');
      final raf = f.openSync(mode: FileMode.write);
      raf.setPositionSync(bytes - 1);
      raf.writeByteSync(0);
      raf.closeSync();
      return f.path;
    }

    // Regression: the send flow's `finally` hid the current snackbar, which
    // also dismissed the "too large" error the instant it appeared, so picking
    // an oversize video looked like nothing happened.
    testWidgets('an oversize video shows its error and keeps it on screen',
        (tester) async {
      final path = sparseVideo(513 * 1024 * 1024);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pickerChannel, (call) async {
        return call.method == 'pickVideo' ? path : null;
      });
      await tester.pumpWidget(_buildHarness(_oneToOneConv()));
      await tester.pump();

      await tester.tap(find.byTooltip('Attach'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gallery'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Video'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      // The pick + file-length checks are real async IO; let them finish.
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 300)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      expect(
        find.text('Video too large (512 MB max). Try a shorter clip.'),
        findsOneWidget,
      );
    });

    testWidgets('a video over 100 MB is sent through the large (chunked) path',
        (tester) async {
      final path = sparseVideo(101 * 1024 * 1024);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pickerChannel, (call) async {
        return call.method == 'pickVideo' ? path : null;
      });
      final storage = SecureStorageInMemory();
      final sessions = SessionRepository(storage);
      await sessions.save(const JwtSession(
        accountId: 'me-acc',
        deviceId: 'my-device',
        jwt: 'jwt',
        username: 'me',
      ));
      final conv = _oneToOneConv();
      final fake = _FakeNotifier(conversation: conv);
      await tester.pumpWidget(
          _buildHarness(conv, notifier: fake, sessions: sessions));
      await tester.pump();

      await tester.tap(find.byTooltip('Attach'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gallery'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Video'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await _pumpUntilFound(tester, find.text('Send video'));
      await tester.tap(find.byTooltip('Send'));
      await tester.pump();
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pumpAndSettle();

      expect(fake.largeVideoSources, hasLength(1));
    });

    testWidgets('a video over 100 MB is not rejected as too large',
        (tester) async {
      final path = sparseVideo(101 * 1024 * 1024);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pickerChannel, (call) async {
        return call.method == 'pickVideo' ? path : null;
      });
      await tester.pumpWidget(_buildHarness(_oneToOneConv()));
      await tester.pump();

      await tester.tap(find.byTooltip('Attach'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gallery'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Video'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 300)));
      await tester.pump(const Duration(milliseconds: 600));

      expect(find.textContaining('too large'), findsNothing);
    });
  });
}
