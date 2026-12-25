import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/crypto/add_member_result.dart';
import 'package:nanb_chat/core/crypto/conversation_crypto_state.dart';
import 'package:nanb_chat/core/crypto/crypto_bridge.dart';
import 'package:nanb_chat/core/crypto/decrypt_mls_result.dart';
import 'package:nanb_chat/core/crypto/mls_exceptions.dart';
import 'package:nanb_chat/core/db/app_database.dart';
import 'package:nanb_chat/core/models/api_error.dart';
import 'package:nanb_chat/core/models/account.dart';
import 'package:nanb_chat/core/models/device.dart';
import 'package:nanb_chat/core/models/envelope.dart';
import 'package:nanb_chat/core/models/jwt_session.dart';
import 'package:nanb_chat/core/network/api_client.dart';
import 'package:nanb_chat/core/network/connection_state.dart';
import 'package:nanb_chat/core/network/ws_client.dart';
import 'package:nanb_chat/core/network/ws_connection_event.dart';
import 'package:nanb_chat/core/network/ws_reconnect_supervisor.dart';
import 'package:nanb_chat/core/secure_storage/secure_storage.dart';
import 'package:nanb_chat/features/chat/conversations_notifier.dart';
import 'package:nanb_chat/features/chat/media_pipeline.dart';
import 'package:nanb_chat/features/chat/pending_upload_staging.dart';
import 'package:nanb_chat/features/chat/video/video_thumbnail_generator.dart';
import 'package:nanb_chat/features/chat/video/video_thumbnail_loader.dart';
import 'package:nanb_chat/features/chat/models/conversation.dart';
import 'package:nanb_chat/features/chat/models/crypto_mode.dart';
import 'package:nanb_chat/features/chat/models/message_control.dart';
import 'package:nanb_chat/features/calls/models/call_signal.dart';
import 'package:nanb_chat/features/chat/models/chat_message.dart';
import 'package:nanb_chat/features/chat/models/client_msg_id_header.dart';
import 'package:nanb_chat/features/chat/models/conversation_state_field.dart';
import 'package:nanb_chat/features/chat/models/conversation_state_update.dart';
import 'package:nanb_chat/features/chat/models/field_version.dart';
import 'package:nanb_chat/features/chat/models/state_field_change.dart';
import 'package:nanb_chat/features/chat/models/message_kind.dart';
import 'package:nanb_chat/core/push/notification_permission_gate.dart';
import 'package:nanb_chat/core/push/push_token_provider.dart';
import 'package:nanb_chat/core/push/push_token_registrar.dart';
import 'package:nanb_chat/features/onboarding/session_repository.dart';

// ---------------------------------------------------------------------------
// Fakes
// ---------------------------------------------------------------------------

class _NoopVideoThumbnailGenerator implements VideoThumbnailGenerator {
  @override
  Future<Uint8List?> generate(String videoPath) async => null;
}

class _FakeApiClient implements ApiClient {
  final List<SubmitMessagePayload> submittedMessages = [];
  final List<String> ackedEnvelopeIds = [];

  /// Devices whose submits fail with a server error.
  final Set<String> unreachable = {};

  @override
  void setBearerToken(String? jwt) {}

  @override
  Future<Account> lookupAccount(String username) async => Account(
        accountId: 'acc-$username',
        username: username,
        identityPubKey: [1, 2, 3],
        x25519PubKey: [4, 5, 6],
      );

  @override
  Future<List<Device>> listDevices() async => const [
        Device(
            deviceId: 'self-device-id',
            accountId: 'self-acc',
            devicePubKey: [1]),
        Device(
            deviceId: 'self-dev-2', accountId: 'self-acc', devicePubKey: [2]),
      ];

  @override
  Future<FetchKeyPackageResult> lookupKeyPackage(String username) async =>
      throw UnimplementedError();

  @override
  Future<SubmitMessageResult> submitMessage(SubmitMessagePayload payload) async {
    if (unreachable.contains(payload.recipientDeviceId)) {
      throw const ApiError(statusCode: 503, code: 'down', message: 'down');
    }
    submittedMessages.add(payload);
    return SubmitMessageResult(
      envelopeId: 'env-${submittedMessages.length}',
      serverTs: DateTime.now().toUtc(),
    );
  }

  @override
  Future<int> keyPackageCount() async => 50;

  @override
  Future<List<Envelope>> catchupMessages({DateTime? since, int? limit}) async => [];

  @override
  Future<int> ackMessages(List<String> envelopeIds) async {
    ackedEnvelopeIds.addAll(envelopeIds);
    return envelopeIds.length;
  }

  @override
  Future<int> publishKeyPackages(List<List<int>> keyPackages, {bool reset = false}) async => 0;

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError(
        'ApiClient.${invocation.memberName} not stubbed',
      );
}

class _RecordingCrypto implements CryptoBridge {
  /// The MLS group's leaves. Removing one takes it out, as CoreCrypto does.
  final Set<String> leaves = {'self-device-id', 'dev-a', 'dev-b'};

  @override
  Future<Set<String>> groupMemberDeviceIds(String groupId) async => {...leaves};

  @override
  Future<bool> consumeMlsStoreReset() async => false;

  int currentEpochResult = 5;

  /// When non-null, [decryptAndInspect] returns this result instead of the default.
  DecryptMlsResult? nextDecryptResult;

  @override
  Future<String> createGroup({required String conversationId}) async =>
      conversationId;

  @override
  Future<AddMemberResult> addMembers({
    required String groupId,
    required List<List<int>> peerKeyPackages,
  }) async =>
      AddMemberResult(welcome: const [], commit: const []);

  @override
  Future<AddMemberResult> addMember({
    required String groupId,
    required List<int> peerKeyPackage,
  }) async =>
      AddMemberResult(
        welcome: List<int>.filled(8, 0xAA),
        commit: List<int>.filled(8, 0xCC),
      );

  final List<String> removeMemberCalls = [];

  @override
  Future<List<int>> removeMember({
    required String groupId,
    required String targetDeviceId,
  }) async {
    if (targetDeviceId == _selfSession.deviceId) {
      throw const MlsUnknownException(
          'commit', 'The Commit tried to remove self from the group');
    }
    removeMemberCalls.add(targetDeviceId);
    leaves.remove(targetDeviceId);
    return List<int>.filled(8, 0xCD);
  }

  @override
  Future<int> currentEpoch(String groupId) async => currentEpochResult;

  @override
  Future<List<int>> encrypt({
    required String groupId,
    required List<int> plaintext,
  }) async =>
      List<int>.from(plaintext);

  @override
  Future<DecryptMlsResult> decryptAndInspect({
    required String groupId,
    required List<int> ciphertext,
  }) async {
    final next = nextDecryptResult;
    if (next != null) {
      nextDecryptResult = null;
      return next;
    }
    return DecryptMlsResult(
      plaintext: List<int>.from(ciphertext),
      selfRemoved: false,
      newEpoch: null,
    );
  }

  // ── passthrough stubs ─────────────────────────────────────────────────────

  @override
  Future<IdentityHandle> generateIdentity({List<int>? seed}) async =>
      IdentityHandle(id: 'h', publicKey: const [], x25519PublicKey: const []);

  @override
  Future<IdentityHandle?> currentIdentity() async => null;

  @override
  Future<List<int>> signWithIdentity(IdentityHandle handle, List<int> payload) async =>
      List<int>.filled(64, 0);

  @override
  Future<List<int>> mintKeyPackage(IdentityHandle handle) async => const <int>[];

  @override
  Future<List<List<int>>> mintKeyPackages({int count = 100}) async =>
      List.generate(count, (i) => List<int>.filled(64, i & 0xff));

  @override
  Future<ConversationCryptoState> initConversationCrypto({
    required String conversationId,
    required List<int> peerX25519PubKey,
  }) async =>
      ConversationCryptoState(
        conversationId: conversationId,
        sendCounter: 0,
        sendChainKey: List<int>.filled(32, 0),
        recvCounter: 0,
        recvChainKey: List<int>.filled(32, 0),
      );

  @override
  Future<EncryptResult> encryptMessage({
    required ConversationCryptoState state,
    required List<int> plaintext,
  }) async =>
      EncryptResult(
        ciphertext: List<int>.from(plaintext),
        newState: state.copyWith(sendCounter: state.sendCounter + 1),
      );

  @override
  Future<DecryptResult> decryptMessage({
    required ConversationCryptoState state,
    required List<int> ciphertext,
  }) async =>
      DecryptResult(
        plaintext: List<int>.from(ciphertext),
        newState: state.copyWith(recvCounter: state.recvCounter + 1),
      );

  @override
  void clearConversationCrypto(String conversationId) {}

  @override
  Future<void> wipe() async {}

  @override
  Future<List<int>?> rawIdentitySeed() async => List<int>.filled(32, 0);

  @override
  Future<void> mlsInit() async {}

  @override
  Future<void> mlsEnsureClient(String deviceId) async {}

  @override
  Future<void> mlsInitReadOnly() async {}

  @override
  Future<void> mlsWipe() async {}

  @override
  Future<String> processWelcome(List<int> welcomeBytes) async => 'stub-group';

  @override
  Future<void> processCommit({
    required String groupId,
    required List<int> commitBytes,
  }) async {}

  @override
  Future<List<int>> decrypt({
    required String groupId,
    required List<int> ciphertext,
  }) async =>
      List<int>.from(ciphertext);

  @override
  Future<String> replaceGroup({
    required String localGroupId,
    required List<int> foreignWelcome,
  }) async =>
      localGroupId;

  @override
  Future<void> wipeGroup(String groupId) async {}
}

class _FakeWs implements WsClient {
  @override
  void sendEphemeral(Map<String, dynamic> frame) {}

  @override
  bool sendAckFrame(List<String> envelopeIds) => false;

  @override
  bool get isConnected => false;

  /// Default: no socket, so the notifier falls back to HTTP — preserving the
  /// pre-existing behaviour of every test that doesn't care about the socket
  /// drain path.
  @override
  Future<List<Envelope>> catchupOverSocket(
    String clientRef, {
    int? limit,
    DateTime? since,
    Duration timeout = const Duration(seconds: 10),
  }) async =>
      throw const WsNotConnectedException();

  @override
  Future<({String envelopeId, DateTime serverTs})> sendAndAwaitAck(
    Map<String, dynamic> frame,
    String clientRef, {
    Duration timeout = const Duration(seconds: 10),
  }) async =>
      throw const WsNotConnectedException();
  final _ctrl = StreamController<Envelope>.broadcast();
  @override
  Stream<Envelope> get envelopes => _ctrl.stream;

  @override
  Stream<void> get disconnects => const Stream<void>.empty();
  @override
  Future<bool> probe({Duration timeout = const Duration(seconds: 5)}) async =>
      false;
  @override
  Future<void> connect(String jwt) async {}
  @override
  Future<void> disconnect() async {}
  Future<void> dispose() async => _ctrl.close();
}

class _FakeSupervisor extends ChangeNotifier implements WsReconnectSupervisor {
  final WsClient wsClient;
  final SessionRepository sessions;
  ConnectionState _state = ConnectionState.connecting;
  final _eventsCtrl = StreamController<WsConnectionEvent>.broadcast();
  bool _disposed = false;

  _FakeSupervisor({required this.wsClient, required this.sessions});

  @override
  ConnectionState get state => _state;

  @override
  Stream<WsConnectionEvent> get events => _eventsCtrl.stream;

  @override
  Future<void> start() async {
    final s = await sessions.current();
    if (s == null) return;
    await wsClient.connect(s.jwt);
    _state = ConnectionState.connected;
    notifyListeners();
    _eventsCtrl.add(const Reconnected());
  }

  @override
  Future<void> stop() async {
    _state = ConnectionState.connecting;
    notifyListeners();
  }

  @override
  void onAppResumed() {}

  @override
  void clearSignedOut() {}

  @override
  void forceReconnect({String source = 'unknown'}) {}

  @override
  Future<void> verifyConnectionOrReconnect({Duration? backgroundedFor}) async {}

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _eventsCtrl.close();
    super.dispose();
  }
}

class _FakeMediaPipeline implements MediaPipeline {
  @override
  Future<MediaDescriptor> upload({
    required MessageKind kind,
    required List<int> plaintext,
    required String mimeType,
    String? filename,
    List<int>? waveform,
    int? durationMs,
    List<String>? authorizedAccountIds,
  }) async =>
      throw UnimplementedError();

  @override
  Future<List<int>> download(MediaDescriptor descriptor) async =>
      throw UnimplementedError();
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

const _selfSession = JwtSession(
  accountId: 'self-acc',
  deviceId: 'self-device-id',
  jwt: 'jwt',
  username: 'self',
);

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------


final _chat = Conversation.oneToOneId('self-acc', 'acc-peer');

Conversation _blockedChat({CryptoMode mode = CryptoMode.mls}) => Conversation(
      id: _chat,
      peerUsername: '@peer',
      peerAccountId: 'acc-peer',
      peerDeviceId: 'dev-a',
      peerIdentityPubKey: const [1],
      peerX25519PubKey: const [2],
      messages: [
        ChatMessage(
          envelopeId: 'old',
          conversationId: _chat,
          senderDeviceId: 'dev-a',
          body: 'before the block',
          serverTs: DateTime.utc(2026, 5, 15),
          mine: false,
        ),
      ],
      unreadCount: 0,
      cryptoMode: mode,
      blocked: true,
    );

String _withId(String id, String body) =>
    '${ClientMsgIdHeader(id).encodePrefix()}$body';

void main() {
  late _FakeApiClient api;
  late SecureStorageInMemory storage;
  late SessionRepository sessions;
  late AppDatabaseInMemory db;
  late _FakeWs ws;
  late _FakeSupervisor supervisor;
  late ConversationsNotifier notifier;
  var sequence = 0;

  Future<void> receive(
    String conversationId,
    String body, {
    String sender = 'dev-a',
    String type = EnvelopeType.mlsApplication,
  }) async {
    await notifier.handleEnvelopeForTest(Envelope(
      envelopeId: 'in-${++sequence}',
      version: 'v1',
      domain: 'nanb.link',
      envelopeType: type,
      conversationId: conversationId,
      senderDeviceId: sender,
      recipientAccountId: 'self-acc',
      recipientDeviceId: 'self-device-id',
      ciphertext: utf8.encode(body),
      serverTs: DateTime.utc(2026, 5, 16, 12, 0, sequence),
    ));
    await pumpEventQueue();
  }

  setUp(() async {
    api = _FakeApiClient();
    storage = SecureStorageInMemory();
    sessions = SessionRepository(storage);
    db = AppDatabaseInMemory();
    ws = _FakeWs();
    supervisor = _FakeSupervisor(wsClient: ws, sessions: sessions);
    await sessions.save(_selfSession);
    notifier = ConversationsNotifier(
      apiClient: api,
      wsClient: ws,
      supervisor: supervisor,
      crypto: _RecordingCrypto(),
      sessions: sessions,
      database: db,
      secureStorage: storage,
      media: _FakeMediaPipeline(),
      pushRegistrar:
          PushTokenRegistrar(api: api, provider: PushTokenProviderStub()),
      notificationPermissionGate: NotificationPermissionGate(
        seam: NotificationPermissionSeamStub(),
        storage: storage,
      ),
      videoThumbnailLoader: VideoThumbnailLoader(
        generator: _NoopVideoThumbnailGenerator(),
      ),
      pendingUploadStaging: PendingUploadStagingInMemory(),
    );
    await notifier.connect();
    await pumpEventQueue();
    notifier.seed(_blockedChat());
    await db.upsertConversation(_blockedChat());
  });

  tearDown(() async {
    notifier.dispose();
    supervisor.dispose();
    await ws.dispose();
  });

  Conversation chat() => notifier.byId(_chat)!;

  Iterable<String> bodies() => chat().messages.map((m) => m.body);

  group('a message from a blocked contact', () {
    test('is not shown', () async {
      await receive(_chat, 'let me in');

      expect(bodies(), ['before the block']);
    });

    test('is not stored', () async {
      await receive(_chat, 'let me in');

      expect((await db.loadMessages(_chat, limit: 50)).map((m) => m.body),
          isNot(contains('let me in')));
    });

    test('does not count as unread', () async {
      await receive(_chat, 'let me in');

      expect(chat().unreadCount, 0);
    });

    test('is acked', () async {
      await receive(_chat, 'let me in');

      expect(api.ackedEnvelopeIds, ['in-$sequence']);
    });

    test('gets no receipt', () async {
      await receive(_chat, 'let me in');

      expect(api.submittedMessages, isEmpty);
    });

    test('stays away when resent after the unblock', () async {
      await receive(_chat, _withId('m1', 'let me in'));
      await notifier.setBlocked(_chat, false);

      await receive(_chat, _withId('m1', 'let me in'));

      expect(bodies(), ['before the block']);
    });

    test('a new one after the unblock arrives', () async {
      await receive(_chat, 'let me in');
      await notifier.setBlocked(_chat, false);

      await receive(_chat, 'hello again');

      expect(bodies(), ['before the block', 'hello again']);
    });

    test('still advances the ratchet', () async {
      notifier.seed(_blockedChat(mode: CryptoMode.ratchet));
      await db.saveConversationCryptoState(ConversationCryptoState(
        conversationId: _chat,
        sendCounter: 0,
        sendChainKey: List<int>.filled(32, 0),
        recvCounter: 0,
        recvChainKey: List<int>.filled(32, 0),
      ));

      await receive(_chat, 'let me in', type: EnvelopeType.textLegacy);

      final state = await db.loadConversationCryptoState(_chat);
      expect(state?.recvCounter, 1);
    });
  });

  test('a blocked chat deleted and messaged again holds no message', () async {
    await notifier.deleteConversation(_chat);

    await receive(_chat, 'let me in');

    expect(notifier.byId(_chat)?.messages ?? const <ChatMessage>[], isEmpty);
  });

  group('controls while blocked', () {
    test('their reaction is not applied', () async {
      await receive(
          _chat,
          const MessageControl.reaction(targetEnvelopeId: 'old', emoji: 'x')
              .encode());

      expect(chat().messages.single.reactions, isEmpty);
    });

    test('their call does not reach the call layer', () async {
      final ringing = <String>[];
      notifier.onCallSignal = (conversationId, _, _) {
        ringing.add(conversationId);
      };

      await receive(
          _chat,
          CallSignal.invite(
                  callId: 'c1',
                  mediaKind: CallMediaKind.audio,
                  fromDeviceId: 'dev-a')
              .encode());

      expect(ringing, isEmpty);
    });

    test('our other device still unblocks them', () async {
      await receive(
        _chat,
        MessageControl.conversationState(ConversationStateUpdate({
          ConversationStateField.blocked: StateFieldChange.flag(
              false,
              FieldVersion(
                  DateTime.now().millisecondsSinceEpoch + 1000, 'self-dev-2')),
        })).encode(),
        sender: 'self-dev-2',
      );

      expect(chat().blocked, isFalse);
    });

    test('a message from our other device is still shown', () async {
      await receive(_chat, 'sent from my laptop', sender: 'self-dev-2');

      expect(bodies(), contains('sent from my laptop'));
    });
  });
}
