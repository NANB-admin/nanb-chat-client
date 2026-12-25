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
import 'package:nanb_chat/features/chat/models/conversation_kind.dart';
import 'package:nanb_chat/features/chat/models/crypto_mode.dart';
import 'package:nanb_chat/features/chat/models/group_member.dart';
import 'package:nanb_chat/features/chat/models/message_control.dart';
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


GroupMember _member(String name, {bool admin = false, String? device}) =>
    GroupMember(
      accountId: name == 'self' ? 'self-acc' : 'acc-@$name',
      username: '@$name',
      deviceId: device ??
          (name == 'self' ? 'self-device-id' : 'dev-$name'),
      identityPubKey: const [1],
      x25519PubKey: const [2],
      isAdmin: admin,
      isSelf: name == 'self',
    );

Conversation _group(List<GroupMember> members) => Conversation(
      id: 'group:g1',
      peerUsername: '',
      peerAccountId: '',
      peerDeviceId: '',
      peerIdentityPubKey: const [],
      messages: const [],
      unreadCount: 0,
      kind: ConversationKind.group,
      groupName: 'Test Group',
      members: members,
      mlsEpoch: 1,
      cryptoMode: CryptoMode.mls,
    );

void main() {
  late _FakeApiClient api;
  late _RecordingCrypto crypto;
  late SecureStorageInMemory storage;
  late SessionRepository sessions;
  late AppDatabaseInMemory db;
  late _FakeWs ws;
  late _FakeSupervisor supervisor;
  late ConversationsNotifier notifier;
  var sequence = 0;

  ConversationsNotifier build() => ConversationsNotifier(
        apiClient: api,
        wsClient: ws,
        supervisor: supervisor,
        crypto: crypto,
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

  Future<void> seed(List<GroupMember> members) async {
    notifier.seed(_group(members));
    await db.upsertConversation(_group(members));
    await db.upsertGroupMembers('group:g1', members);
  }

  /// self is the only admin.
  Future<void> seedSelfAdmin() => seed(
      [_member('self', admin: true), _member('a'), _member('b')]);

  Future<void> receiveLeave(String sender) async {
    await notifier.handleEnvelopeForTest(Envelope(
      envelopeId: 'leave-${++sequence}',
      version: 'v1',
      domain: 'nanb.link',
      envelopeType: EnvelopeType.mlsApplication,
      conversationId: 'group:g1',
      senderDeviceId: sender,
      recipientAccountId: 'self-acc',
      recipientDeviceId: 'self-device-id',
      ciphertext: utf8.encode(const MessageControl.groupLeave().encode()),
      serverTs: DateTime.utc(2026, 5, 16, 12),
    ));
    await pumpEventQueue();
  }

  Iterable<String> sentTo(String type) => api.submittedMessages
      .where((p) => p.envelopeType == type)
      .map((p) => p.recipientDeviceId);

  Iterable<String> leavesSentTo() => api.submittedMessages
      .where((p) =>
          MessageControl.tryDecode(utf8.decode(p.ciphertext))?.isGroupLeave ??
          false)
      .map((p) => p.recipientDeviceId);

  GroupMember row(String username) => notifier
      .byId('group:g1')!
      .members
      .firstWhere((m) => m.username == username);

  setUp(() async {
    api = _FakeApiClient();
    crypto = _RecordingCrypto();
    storage = SecureStorageInMemory();
    sessions = SessionRepository(storage);
    db = AppDatabaseInMemory();
    ws = _FakeWs();
    supervisor = _FakeSupervisor(wsClient: ws, sessions: sessions);
    await sessions.save(_selfSession);
    notifier = build();
    // No in-memory backoff: what fails waits for the next reconnect.
    notifier.fanoutLegRetryDelays = const [];
    await notifier.connect();
    await pumpEventQueue();
  });

  tearDown(() async {
    notifier.dispose();
    supervisor.dispose();
    await ws.dispose();
  });

  group('leaving', () {
    Future<void> leave() async {
      await seedSelfAdmin();
      await notifier.removeMemberFromGroup(
          conversationId: 'group:g1', targetDeviceId: 'self-device-id');
      await pumpEventQueue();
    }

    test('tells every other member device', () async {
      await leave();

      expect(leavesSentTo(), ['dev-a', 'dev-b']);
    });

    test('commits no removal of its own', () async {
      await leave();

      expect(sentTo(EnvelopeType.mlsHandshake), isEmpty);
    });

    test('removes the chat', () async {
      await leave();

      expect(notifier.byId('group:g1'), isNull);
    });

    test('by deleting the chat also tells the members', () async {
      await seedSelfAdmin();

      await notifier.deleteConversation('group:g1');
      await pumpEventQueue();

      expect(leavesSentTo(), ['dev-a', 'dev-b']);
    });

    test('a notice that could not be sent goes out after a reconnect',
        () async {
      api.unreachable.addAll(['dev-a', 'dev-b']);
      await leave();
      api.unreachable.clear();

      await supervisor.start();
      await pumpEventQueue();

      expect(leavesSentTo(), ['dev-a', 'dev-b']);
    });
  });

  group('a member left', () {
    test('the elected device removes their leaf', () async {
      await seedSelfAdmin();

      await receiveLeave('dev-a');

      expect(crypto.removeMemberCalls, ['dev-a']);
    });

    test('the removal commit goes to the remaining devices only', () async {
      await seedSelfAdmin();

      await receiveLeave('dev-a');

      expect(sentTo(EnvelopeType.mlsHandshake), ['dev-b']);
    });

    test('they are dropped from the member list at once', () async {
      await seed([
        _member('self'),
        _member('a', admin: true),
        _member('b'),
      ]);

      await receiveLeave('dev-b');

      expect(notifier.byId('group:g1')!.members.map((m) => m.username),
          ['@self', '@a']);
    });

    test('a device that is not elected does not commit at once', () async {
      await seed([
        _member('self'),
        _member('a', admin: true),
        _member('b'),
      ]);

      await receiveLeave('dev-b');

      expect(crypto.removeMemberCalls, isEmpty);
    });

    test('the next device removes them if the elected one never does',
        () async {
      notifier.groupDepartureRankStep = const Duration(milliseconds: 50);
      await seed([
        _member('self'),
        _member('a', admin: true),
        _member('b'),
      ]);

      await receiveLeave('dev-b');
      await Future<void>.delayed(const Duration(milliseconds: 150));

      expect(crypto.removeMemberCalls, ['dev-b']);
    });

    test('nothing is committed once their leaf is already gone', () async {
      await seedSelfAdmin();
      crypto.leaves.remove('dev-a');

      await receiveLeave('dev-a');

      expect(crypto.removeMemberCalls, isEmpty);
    });

    test('a removal still owed survives a restart', () async {
      await seed([
        _member('self'),
        _member('a', admin: true),
        _member('b'),
      ]);
      await receiveLeave('dev-b');
      notifier.dispose();
      notifier = build();
      notifier.groupDepartureRankStep = Duration.zero;

      await notifier.connect();
      await pumpEventQueue();

      expect(crypto.removeMemberCalls, ['dev-b']);
    });

    test('a removal owed in a group we then left is dropped', () async {
      final members = [
        _member('self'),
        _member('a', admin: true),
        _member('b'),
      ];
      await seed(members);
      await receiveLeave('dev-b');
      await notifier.deleteConversation('group:g1');
      notifier.groupDepartureRankStep = Duration.zero;
      // Added back to the group, along with everyone.
      await seed(members);

      await supervisor.start();
      await pumpEventQueue();

      expect(crypto.removeMemberCalls, isEmpty);
    });

    test('a sole admin leaving passes admin to one remaining member',
        () async {
      await seed([
        _member('self'),
        _member('a', admin: true),
        _member('b'),
      ]);

      await receiveLeave('dev-a');

      expect(row('@b').isAdmin, isTrue);
    });

    test('a sender outside the member list removes nobody', () async {
      await seedSelfAdmin();

      await receiveLeave('dev-stranger');

      expect(crypto.removeMemberCalls, isEmpty);
    });

    test('our own other device leaving removes the chat here', () async {
      await seed([
        _member('self', admin: true),
        _member('self', admin: true, device: 'self-dev-2'),
        _member('a'),
      ]);

      await receiveLeave('self-dev-2');

      expect(notifier.byId('group:g1'), isNull);
    });
  });

  group('removing a member when a device cannot be reached', () {
    Future<void> remove() async {
      await seedSelfAdmin();
      api.unreachable.add('dev-b');
      await notifier.removeMemberFromGroup(
          conversationId: 'group:g1', targetDeviceId: 'dev-a');
    }

    test('still updates the member list', () async {
      await remove();

      expect(notifier.byId('group:g1')!.members.map((m) => m.username),
          ['@self', '@b']);
    });

    test('sends the commit again after a reconnect', () async {
      await remove();
      api.unreachable.clear();

      await supervisor.start();
      await pumpEventQueue();

      expect(sentTo(EnvelopeType.mlsHandshake), contains('dev-b'));
    });
  });
}
