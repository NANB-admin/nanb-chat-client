import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:nanb_chat/core/crypto/crypto_bridge.dart';
import 'package:nanb_chat/core/db/app_database.dart';
import 'package:nanb_chat/core/models/account.dart';
import 'package:nanb_chat/core/models/api_error.dart';
import 'package:nanb_chat/core/models/jwt_session.dart';
import 'package:nanb_chat/core/network/api_client.dart';
import 'package:nanb_chat/core/network/connection_state.dart';
import 'package:nanb_chat/core/network/ws_client.dart';
import 'package:nanb_chat/core/network/ws_reconnect_supervisor.dart';
import 'package:nanb_chat/core/push/notification_permission_gate.dart';
import 'package:nanb_chat/core/push/push_token_provider.dart';
import 'package:nanb_chat/core/push/push_token_registrar.dart';
import 'package:nanb_chat/core/secure_storage/secure_storage.dart';
import 'package:nanb_chat/features/chat/conversations_notifier.dart';
import 'package:nanb_chat/features/chat/media_pipeline.dart';
import 'package:nanb_chat/features/chat/models/chat_message.dart';
import 'package:nanb_chat/features/chat/models/conversation.dart';
import 'package:nanb_chat/features/chat/models/conversation_kind.dart';
import 'package:nanb_chat/features/chat/models/crypto_mode.dart';
import 'package:nanb_chat/features/chat/models/group_member.dart';
import 'package:nanb_chat/features/chat/models/message_kind.dart';
import 'package:nanb_chat/features/chat/models/view_once_header.dart';
import 'package:nanb_chat/features/chat/pending_upload_staging.dart';
import 'package:nanb_chat/features/chat/video/video_thumbnail_loader.dart';
import 'package:nanb_chat/features/onboarding/session_repository.dart';

class _MockApi extends Mock implements ApiClient {}

class _MockWs extends Mock implements WsClient {}

class _MockSupervisor extends Mock implements WsReconnectSupervisor {}

class _MockCrypto extends Mock implements CryptoBridge {}

class _MockMedia extends Mock implements MediaPipeline {}

class _MockThumbs extends Mock implements VideoThumbnailLoader {}

/// Can hold a page read open until [release] completes.
class _GatedDb extends AppDatabaseInMemory {
  Completer<void>? release;

  @override
  Future<List<ChatMessage>> loadMessages(String conversationId,
      {required int limit, int? beforeServerTsMs, topic}) async {
    await release?.future;
    return super.loadMessages(conversationId,
        limit: limit, beforeServerTsMs: beforeServerTsMs, topic: topic);
  }
}

const _group = 'group:g1';
const _direct = '1to1:me:bob';

GroupMember _member(String who, {bool isSelf = false}) => GroupMember(
      accountId: 'acc-$who',
      username: who,
      deviceId: 'dev-$who',
      identityPubKey: const [1],
      x25519PubKey: const [2],
      isAdmin: isSelf,
      isSelf: isSelf,
    );

void main() {
  late _MockApi api;
  late _MockCrypto crypto;
  late _GatedDb db;
  late ConversationsNotifier notifier;

  setUpAll(() {
    registerFallbackValue(SubmitMessagePayload(
      conversationId: 'x',
      envelopeType: 'x',
      recipientAccountId: 'x',
      recipientDeviceId: 'x',
      ciphertext: const [],
    ));
    registerFallbackValue(<String, dynamic>{});
  });

  setUp(() async {
    api = _MockApi();
    crypto = _MockCrypto();
    db = _GatedDb();
    final ws = _MockWs();
    final supervisor = _MockSupervisor();
    final storage = SecureStorageInMemory();
    final sessions = SessionRepository(storage);
    await sessions.save(const JwtSession(
        accountId: 'acc-me', deviceId: 'dev-me', jwt: 'j', username: 'me'));
    when(() => supervisor.state).thenReturn(ConnectionState.connecting);
    when(() => supervisor.stop()).thenAnswer((_) async {});
    when(() => ws.disconnect()).thenAnswer((_) async {});
    when(() => ws.isConnected).thenReturn(false);
    when(() => ws.sendAndAwaitAck(any(), any()))
        .thenThrow(const WsNotConnectedException());
    when(() => crypto.encrypt(
            groupId: any(named: 'groupId'),
            plaintext: any(named: 'plaintext')))
        .thenAnswer((_) async => const [7]);
    when(() => api.submitMessage(any())).thenAnswer((_) async => _accepted());

    await db.open(masterKeyHex: '00');
    await db.upsertConversation(Conversation(
      id: _group,
      peerUsername: '',
      peerAccountId: '',
      peerDeviceId: '',
      peerIdentityPubKey: const [],
      messages: const [],
      unreadCount: 0,
      kind: ConversationKind.group,
      groupName: 'G',
      cryptoMode: CryptoMode.mls,
    ));
    await db.upsertGroupMembers(
        _group, [_member('me', isSelf: true), _member('bob')]);
    await db.upsertConversation(Conversation(
      id: _direct,
      peerUsername: 'bob',
      peerAccountId: 'acc-bob',
      peerDeviceId: 'dev-bob',
      peerIdentityPubKey: const [],
      messages: const [],
      unreadCount: 0,
    ));

    notifier = ConversationsNotifier(
      apiClient: api,
      wsClient: ws,
      supervisor: supervisor,
      crypto: crypto,
      sessions: sessions,
      database: db,
      secureStorage: storage,
      media: _MockMedia(),
      pushRegistrar:
          PushTokenRegistrar(api: api, provider: PushTokenProviderStub()),
      notificationPermissionGate: NotificationPermissionGate(
        seam: NotificationPermissionSeamStub(),
        storage: storage,
      ),
      videoThumbnailLoader: _MockThumbs(),
      pendingUploadStaging: PendingUploadStagingInMemory(),
      submitRetryDelay: (_) async {},
    );
    await notifier.preloadFromDisk();
  });

  tearDown(() => notifier.dispose());

  List<ChatMessage> thread(String id) => notifier.byId(id)!.messages;

  /// What a write-back of a copy taken before the send does to the thread.
  void dropRows() => notifier.setConversation(
      _group, notifier.byId(_group)!.copyWith(messages: const []));

  Future<void> send({bool viewOnce = false}) => notifier.sendMessage(
      conversationId: _group,
      myDeviceId: 'dev-me',
      text: 'link',
      viewOnce: viewOnce);

  test('a sent message is in the thread though its row was dropped in flight',
      () async {
    when(() => api.submitMessage(any())).thenAnswer((_) async {
      dropRows();
      return _accepted();
    });

    await send();

    expect([for (final m in thread(_group)) m.envelopeId], ['srv-1']);
  });

  test('a failed send shows as failed though its row was dropped in flight',
      () async {
    when(() => api.submitMessage(any())).thenAnswer((_) async {
      dropRows();
      throw const ApiError(code: 'bad_request', message: 'no');
    });

    await send().catchError((Object _) {});

    expect([for (final m in thread(_group)) m.failed], [true]);
  });

  test('a message deleted while it is being sent does not come back', () async {
    when(() => api.submitMessage(any())).thenAnswer((_) async {
      await notifier.deleteMessageLocal(_group, thread(_group).single);
      return _accepted();
    });

    await send();

    expect(thread(_group), isEmpty);
  });

  test('a row dropped before the send starts is still sent as view once',
      () async {
    final release = Completer<void>();
    final held = notifier.runLocked(_group, () => release.future);
    final sending = send(viewOnce: true);
    await pumpEventQueue();
    dropRows();
    release.complete();
    await held;
    await sending;

    final plaintext = verify(() => crypto.encrypt(
            groupId: _group, plaintext: captureAny(named: 'plaintext')))
        .captured
        .single as List<int>;
    expect(utf8.decode(plaintext), contains(ViewOnceHeader.prefix));
  });

  test('a message sent while older history loads stays in the thread', () async {
    await db.upsertMessages(_group, [
      for (var i = 0; i < 60; i++)
        ChatMessage(
          envelopeId: 'old-$i',
          conversationId: _group,
          senderDeviceId: 'dev-bob',
          body: 'old',
          serverTs: DateTime.utc(2026, 1, 1, 0, 0, i),
          mine: false,
          kind: MessageKind.text,
        ),
    ]);
    final page = await db.loadMessages(_group, limit: 50);
    notifier.setConversation(
        _group,
        notifier
            .byId(_group)!
            .copyWith(messages: page, hasMoreOlderMessages: true));
    db.release = Completer<void>();

    final loading = notifier.loadOlderMessages(_group);
    await pumpEventQueue();
    final sending = send();
    await pumpEventQueue();
    db.release!.complete();
    await loading;
    await sending;

    expect(thread(_group).last.body, 'link');
  });

  test('a message added while the peer profile refreshes is kept', () async {
    final lookup = Completer<Account>();
    when(() => api.lookupAccount('bob')).thenAnswer((_) => lookup.future);

    final refreshing = notifier.refreshPeerProfile(_direct);
    await pumpEventQueue();
    notifier.setConversation(
        _direct,
        notifier.byId(_direct)!.copyWith(messages: [
          ChatMessage(
            envelopeId: 'newer',
            conversationId: _direct,
            senderDeviceId: 'dev-me',
            body: 'link',
            serverTs: DateTime.utc(2026),
            mine: true,
            kind: MessageKind.text,
          ),
        ]));
    lookup.complete(Account(
      accountId: 'acc-bob',
      username: 'bob',
      identityPubKey: const [9],
      x25519PubKey: const [8],
    ));
    await refreshing;

    expect(thread(_direct).single.envelopeId, 'newer');
  });
}

SubmitMessageResult _accepted() =>
    SubmitMessageResult(envelopeId: 'srv-1', serverTs: DateTime.utc(2026));
