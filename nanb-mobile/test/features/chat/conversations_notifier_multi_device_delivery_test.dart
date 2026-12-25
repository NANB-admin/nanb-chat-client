import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/crypto/add_member_result.dart';
import 'package:nanb_chat/core/crypto/conversation_crypto_state.dart';
import 'package:nanb_chat/core/crypto/crypto_bridge.dart';
import 'package:nanb_chat/core/crypto/decrypt_mls_result.dart';
import 'package:nanb_chat/core/crypto/mls_exceptions.dart';
import 'package:nanb_chat/core/crypto/models/buffered_mls_message.dart';
import 'package:nanb_chat/core/db/app_database.dart';
import 'package:nanb_chat/core/db/durable_writes.dart';
import 'package:nanb_chat/features/chat/services/interrupted_decrypt_log.dart';
import 'package:nanb_chat/features/chat/services/lost_message_recovery.dart';
import 'package:nanb_chat/core/models/account.dart';
import 'package:nanb_chat/core/models/api_error.dart';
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
import 'package:nanb_chat/features/chat/models/chat_message.dart';
import 'package:nanb_chat/features/chat/models/topic_filter.dart';
import 'package:nanb_chat/features/chat/models/conversation.dart';
import 'package:nanb_chat/features/chat/models/message_kind.dart';
import 'package:nanb_chat/features/chat/models/crypto_mode.dart';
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
  List<Device> devices = const [];
  List<DeviceKeyPackageResult> deviceKeyPackages = const [];
  int deviceKpFetches = 0;
  List<AccountDevice> peerDevices = const [];

  @override
  Future<List<Device>> listDevices() async => devices;

  /// When set, the next package lookup fails with it (a dropped connection).
  Object? failNextKpFetch;

  /// Packages by account, for a migration that fetches the peer's and ours.
  /// Unset usernames fall back to [deviceKeyPackages].
  final Map<String, List<DeviceKeyPackageResult>> kpsByUsername = {};

  /// Accounts whose package lookup fails (a dropped connection, a 429).
  final Set<String> failKpFor = {};

  @override
  Future<List<DeviceKeyPackageResult>> lookupDeviceKeyPackages(
      String username) async {
    deviceKpFetches++;
    final fail = failNextKpFetch;
    failNextKpFetch = null;
    if (fail != null) throw fail;
    if (failKpFor.contains(username)) {
      throw const ApiError(code: 'network', message: 'dropped');
    }
    return kpsByUsername[username] ?? deviceKeyPackages;
  }
  final Map<String, FetchKeyPackageResult> _keyPackages = {};

  void stubKeyPackage(String username, List<int> kp) {
    _keyPackages[username] = FetchKeyPackageResult(
      keyPackage: kp,
      replenishNeeded: false,
      remainingForUser: 10,
    );
  }

  @override
  void setBearerToken(String? jwt) {}

  /// The account id the peer's lookup reports (must match the chat's row).
  String peerAccountId = 'peer-acc';

  @override
  Future<Account> lookupAccount(String username) async {
    // Default — returns a minimal account for any username
    return Account(
      accountId: username == 'peer' ? peerAccountId : 'acc-$username',
      username: username,
      identityPubKey: [1, 2, 3],
      x25519PubKey: [4, 5, 6],
      devices: peerDevices,
    );
  }

  @override
  Future<FetchKeyPackageResult> lookupKeyPackage(String username) async {
    final kp = _keyPackages[username];
    if (kp == null) throw KeyPackageExhaustedException('test: no KP for $username');
    return kp;
  }

  /// Errors the next submits to a device throw, in order.
  final Map<String, List<Object>> failSubmitTo = {};

  /// Every submit attempt, including the ones that failed.
  final List<SubmitMessagePayload> attempts = [];

  @override
  Future<SubmitMessageResult> submitMessage(SubmitMessagePayload payload) async {
    attempts.add(payload);
    final pending = failSubmitTo[payload.recipientDeviceId];
    if (pending != null && pending.isNotEmpty) throw pending.removeAt(0);
    submittedMessages.add(payload);
    return SubmitMessageResult(
      envelopeId: 'env-${submittedMessages.length}',
      serverTs: DateTime.now().toUtc(),
    );
  }

  @override
  Future<int> keyPackageCount() async => 50;

  List<Envelope> backlog = [];

  /// Catch-up fetches still to fail.
  int catchupFailures = 0;
  int catchupFetches = 0;

  @override
  Future<List<Envelope>> catchupMessages({DateTime? since, int? limit}) async {
    catchupFetches++;
    if (catchupFailures > 0) {
      catchupFailures--;
      throw const ApiError(code: 'network', message: 'offline');
    }
    return backlog;
  }

  final List<String> acked = [];

  @override
  Future<int> ackMessages(List<String> envelopeIds) async {
    acked.addAll(envelopeIds);
    return envelopeIds.length;
  }

  @override
  Future<int> publishKeyPackages(List<List<int>> keyPackages, {bool reset = false}) async => 0;

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError(
        'ApiClient.${invocation.memberName} not stubbed',
      );
}

/// Behaves like the web database: its writes need flushing.
class _DurableDatabase extends AppDatabaseInMemory implements DurableWrites {
  /// When set, reading a chat's history waits on it.
  Completer<void>? holdLoads;

  @override
  Future<List<ChatMessage>> loadMessages(String conversationId,
      {required int limit,
      int? beforeServerTsMs,
      TopicFilter? topic}) async {
    await holdLoads?.future;
    return super.loadMessages(conversationId,
        limit: limit, beforeServerTsMs: beforeServerTsMs, topic: topic);
  }

  @override
  Future<void> flush() async {}
}

class _RecordingCrypto implements CryptoBridge {
  /// The group as CoreCrypto sees it. Null means this device holds no group.
  Set<String>? members;

  @override
  Future<Set<String>> groupMemberDeviceIds(String groupId) async {
    final m = members;
    if (m == null) throw StateError('no group $groupId');
    return m;
  }

  @override
  Future<bool> consumeMlsStoreReset() async => false;

  int currentEpochResult = 5;

  final List<String> createdGroups = [];

  @override
  Future<String> createGroup({required String conversationId}) async {
    createdGroups.add(conversationId);
    return conversationId;
  }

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
  }) async {
    final m = members;
    if (m != null) members = {...m, utf8.decode(peerKeyPackage)};
    return AddMemberResult(
      welcome: List<int>.filled(8, 0xAA),
      commit: List<int>.filled(8, 0xCC),
    );
  }

  @override
  Future<int> currentEpoch(String groupId) async => currentEpochResult;

  @override
  Future<List<int>> encrypt({
    required String groupId,
    required List<int> plaintext,
  }) async =>
      List<int>.from(plaintext);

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

  /// When true, a ratchet decrypt fails on a chain that already received
  /// something (the sender restarted at counter 0; we hold an older chain).
  bool failAdvancedChains = false;

  @override
  Future<DecryptResult> decryptMessage({
    required ConversationCryptoState state,
    required List<int> ciphertext,
  }) async {
    if (failAdvancedChains && state.recvCounter > 0) {
      throw StateError('stale counter');
    }
    return _decrypted(state, ciphertext);
  }

  DecryptResult _decrypted(ConversationCryptoState state, List<int> ciphertext) =>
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

  final List<String> wipedGroups = [];

  @override
  Future<void> wipeGroup(String groupId) async => wipedGroups.add(groupId);

  /// Devices taken out of a group, in order.
  final List<String> removed = [];

  @override
  Future<List<int>> removeMember({
    required String groupId,
    required String targetDeviceId,
  }) async {
    final m = members;
    if (m != null && !m.contains(targetDeviceId)) {
      throw StateError('not a member');
    }
    removed.add(targetDeviceId);
    if (m != null) members = {...m}..remove(targetDeviceId);
    return List<int>.filled(32, 0xCD);
  }

  @override
  Future<DecryptMlsResult> decryptAndInspect({
    required String groupId,
    required List<int> ciphertext,
  }) async {
    await holdDecrypt?.future;
    final err = decryptError;
    if (err != null) throw err;
    return nextDecrypt ??
        DecryptMlsResult(
          plaintext: List<int>.from(ciphertext),
          selfRemoved: false,
          newEpoch: 0,
        );
  }

  /// When set, every MLS decrypt throws it.
  Object? decryptError;

  /// When set, MLS decrypts wait on it.
  Completer<void>? holdDecrypt;

  /// When set, every MLS decrypt returns it.
  DecryptMlsResult? nextDecrypt;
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
  void push(Envelope env) => _ctrl.add(env);
  void pushDevicesChanged() => _ctrl.add(Envelope(
        envelopeId: '',
        version: 'v1',
        domain: 'nanb.link',
        envelopeType: EnvelopeType.devicesChanged,
        conversationId: '',
        senderDeviceId: '',
        recipientAccountId: 'self-acc',
        recipientDeviceId: 'self-dev',
        ciphertext: const [],
        serverTs: DateTime.utc(2026, 5, 7, 12),
      ));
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
    await holdStart?.future;
  }

  /// When set, [start] does not return until it completes.
  Completer<void>? holdStart;

  void emitReconnected() {
    _state = ConnectionState.connected;
    notifyListeners();
    _eventsCtrl.add(const Reconnected());
  }

  void emitDropped() {
    _state = ConnectionState.reconnecting;
    notifyListeners();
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
  deviceId: 'self-dev',
  jwt: 'jwt',
  username: 'self',
);

Device _device(String id, {String? linkedBy}) => Device(
      deviceId: id,
      accountId: 'self-acc',
      devicePubKey: const [],
      x25519PubKey: const [7, 7, 7],
      linkedByDeviceId: linkedBy,
    );

/// The package carries its device id, so the fake group can grow on addMember.
DeviceKeyPackageResult _kp(String deviceId) =>
    DeviceKeyPackageResult(deviceId: deviceId, keyPackage: utf8.encode(deviceId));

Conversation _oneToOne() => Conversation(
      id: Conversation.oneToOneId('self-acc', 'peer-acc'),
      peerUsername: 'peer',
      peerAccountId: 'peer-acc',
      peerDeviceId: 'peer-dev',
      peerIdentityPubKey: const [],
      messages: const [],
      unreadCount: 0,
      cryptoMode: CryptoMode.mls,
    );

void main() {
  late _FakeApiClient api;
  late SecureStorageInMemory storage;
  late SessionRepository sessions;
  late _FakeWs ws;
  late _FakeSupervisor supervisor;
  late ConversationsNotifier notifier;
  late _RecordingCrypto crypto;
  late AppDatabaseInMemory database;

  setUp(() async {
    api = _FakeApiClient();
    crypto = _RecordingCrypto();
    database = _DurableDatabase();
    storage = SecureStorageInMemory();
    sessions = SessionRepository(storage);
    ws = _FakeWs();
    supervisor = _FakeSupervisor(wsClient: ws, sessions: sessions);
    await sessions.save(_selfSession);
    notifier = ConversationsNotifier(
      apiClient: api,
      wsClient: ws,
      supervisor: supervisor,
      crypto: crypto,
      sessions: sessions,
      database: database,
      secureStorage: storage,
      media: _FakeMediaPipeline(),
      pushRegistrar:
          PushTokenRegistrar(api: api, provider: PushTokenProviderStub()),
      notificationPermissionGate: NotificationPermissionGate(
        seam: NotificationPermissionSeamStub(),
        storage: storage,
      ),
      videoThumbnailLoader:
          VideoThumbnailLoader(generator: _NoopVideoThumbnailGenerator()),
      pendingUploadStaging: PendingUploadStagingInMemory(),
    );
  });

  tearDown(() async {
    notifier.dispose();
    supervisor.dispose();
    await ws.dispose();
  });

  Future<void> connectWith({
    required List<Device> devices,
    List<DeviceKeyPackageResult> kps = const [],
    List<Conversation> convos = const [],
    Set<String>? members = const {'self-dev', 'peer-dev'},
  }) async {
    api.devices = devices;
    api.deviceKeyPackages = kps;
    crypto.members = members;
    for (final c in convos) {
      notifier.seed(c);
    }
    await notifier.connect();
    await pumpEventQueue();
  }

  List<SubmitMessagePayload> welcomesTo(String deviceId) => api
      .submittedMessages
      .where((p) =>
          p.envelopeType == EnvelopeType.mlsWelcome &&
          p.recipientDeviceId == deviceId)
      .toList();

  Future<void> send(String convoId, String text) async {
    await notifier.sendMessage(
        conversationId: convoId, myDeviceId: 'self-dev', text: text);
    await pumpEventQueue();
  }

  List<String> appCopiesTo() => [
        for (final p in api.submittedMessages)
          if (p.envelopeType != EnvelopeType.mlsWelcome &&
              p.envelopeType != EnvelopeType.mlsHandshake)
            p.recipientDeviceId,
      ];

  group('who an MLS 1:1 message is sent to', () {
    test('every device in the group except this one', () async {
      // The peer's second phone is a member even though our cached directory
      // never listed it.
      api.peerDevices = const [AccountDevice(deviceId: 'peer-dev')];
      await connectWith(
        devices: [_device('self-dev'), _device('sibling')],
        convos: [_oneToOne()],
        members: {'self-dev', 'sibling', 'peer-dev', 'peer-dev-2'},
      );
      api.submittedMessages.clear();

      await send(_oneToOne().id, 'hi');

      expect(appCopiesTo()..sort(), ['peer-dev', 'peer-dev-2', 'sibling']);
    });

    test('not a listed device that is outside the group', () async {
      // It can't open the copy, and its failed decrypt drives a rebuild.
      api.peerDevices = const [
        AccountDevice(deviceId: 'peer-dev'),
        AccountDevice(deviceId: 'peer-dev-left-out'),
      ];
      await connectWith(
        devices: [_device('self-dev')],
        convos: [_oneToOne()],
        members: {'self-dev', 'peer-dev'},
      );
      api.submittedMessages.clear();

      await send(_oneToOne().id, 'hi');

      expect(appCopiesTo(), ['peer-dev']);
    });

    test('the directory when the group cannot be read', () async {
      api.peerDevices = const [
        AccountDevice(deviceId: 'peer-dev'),
        AccountDevice(deviceId: 'peer-dev-2'),
      ];
      await connectWith(
        devices: [_device('self-dev')],
        convos: [_oneToOne()],
        members: null,
      );
      api.submittedMessages.clear();

      await send(_oneToOne().id, 'hi');

      expect(appCopiesTo()..sort(), ['peer-dev', 'peer-dev-2']);
    });
  });

  test('a first catch-up that fails during connect is retried', () async {
    api.catchupFailures = 1;
    supervisor.holdStart = Completer<void>();
    api.devices = [_device('self-dev')];
    crypto.members = {'self-dev', 'peer-dev'};
    notifier.seed(_oneToOne());
    final connecting = notifier.connect();

    await Future<void>.delayed(const Duration(milliseconds: 2500));
    final fetches = api.catchupFetches;
    supervisor.holdStart!.complete();
    await connecting;

    expect(fetches, greaterThan(1));
  });

  group('a device whose copy failed', () {
    setUp(() {
      notifier.fanoutLegRetryDelays = const [Duration.zero];
    });

    test('gets it again once the rest were delivered', () async {
      api.peerDevices = const [AccountDevice(deviceId: 'peer-dev')];
      await connectWith(
        devices: [_device('self-dev'), _device('sibling')],
        convos: [_oneToOne()],
        members: {'self-dev', 'sibling', 'peer-dev'},
      );
      api.submittedMessages.clear();
      api.failSubmitTo['sibling'] = [
        const ApiError(code: 'internal', message: 'busy', statusCode: 503),
      ];

      await send(_oneToOne().id, 'hi');
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await pumpEventQueue();

      expect(appCopiesTo(), contains('sibling'));
    });

    test('is not retried when the server refused that copy', () async {
      api.peerDevices = const [AccountDevice(deviceId: 'peer-dev')];
      await connectWith(
        devices: [_device('self-dev'), _device('sibling')],
        convos: [_oneToOne()],
        members: {'self-dev', 'sibling', 'peer-dev'},
      );
      api.attempts.clear();
      api.failSubmitTo['sibling'] = [
        const ApiError(
            code: 'account_not_found', message: 'revoked', statusCode: 404),
      ];

      await send(_oneToOne().id, 'hi');
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await pumpEventQueue();

      expect(api.attempts.where((p) => p.recipientDeviceId == 'sibling'),
          hasLength(1));
    });

    test('does not get a message unsent in the meantime', () async {
      notifier.fanoutLegRetryDelays = const [];
      api.peerDevices = const [AccountDevice(deviceId: 'peer-dev')];
      await connectWith(
        devices: [_device('self-dev'), _device('sibling')],
        convos: [_oneToOne()],
        members: {'self-dev', 'sibling', 'peer-dev'},
      );
      api.failSubmitTo['sibling'] = [
        const ApiError(code: 'internal', message: 'busy', statusCode: 503),
      ];
      await send(_oneToOne().id, 'hi');
      await notifier.deleteMessageLocal(_oneToOne().id,
          notifier.conversations.single.messages.single);
      api.submittedMessages.clear();

      supervisor.emitReconnected();
      await pumpEventQueue();
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(appCopiesTo(), isNot(contains('sibling')));
    });

    test('gets it on the next reconnect once the retries ran out', () async {
      notifier.fanoutLegRetryDelays = const [];
      api.peerDevices = const [AccountDevice(deviceId: 'peer-dev')];
      await connectWith(
        devices: [_device('self-dev'), _device('sibling')],
        convos: [_oneToOne()],
        members: {'self-dev', 'sibling', 'peer-dev'},
      );
      api.submittedMessages.clear();
      api.failSubmitTo['sibling'] = [TimeoutException('slow')];
      await send(_oneToOne().id, 'hi');

      supervisor.emitReconnected();
      await pumpEventQueue();

      expect(appCopiesTo(), contains('sibling'));
    });

    test('does not hold up the sent message', () async {
      notifier.fanoutLegRetryDelays = const [Duration(hours: 1)];
      api.peerDevices = const [AccountDevice(deviceId: 'peer-dev')];
      await connectWith(
        devices: [_device('self-dev'), _device('sibling')],
        convos: [_oneToOne()],
        members: {'self-dev', 'sibling', 'peer-dev'},
      );
      api.failSubmitTo['sibling'] = [TimeoutException('slow')];

      await send(_oneToOne().id, 'hi');

      final sent = notifier.conversations
          .firstWhere((c) => c.id == _oneToOne().id)
          .messages
          .single;
      expect(sent.outboxId, isEmpty);
    });
  });

  group('building the group for a 1:1 still on ratchet', () {
    setUp(() => api.peerAccountId = 'zpeer-acc');

    Conversation ratchetChat() => Conversation(
          // A peer account sorting after ours, so this device leads the build.
          id: Conversation.oneToOneId('self-acc', 'zpeer-acc'),
          peerUsername: 'peer',
          peerAccountId: 'zpeer-acc',
          peerDeviceId: 'peer-dev',
          peerIdentityPubKey: const [],
          peerX25519PubKey: const [4, 5, 6],
          messages: const [],
          unreadCount: 0,
          cryptoMode: CryptoMode.ratchet,
        );

    test('waits when our own devices\' packages could not be fetched',
        () async {
      // A group of just us and the peer strands our other devices, and the
      // rebuild that puts them back voids whatever was sent in between.
      api.peerDevices = const [
        AccountDevice(deviceId: 'peer-dev', x25519PubKey: [4, 5, 6]),
      ];
      api.kpsByUsername['peer'] = [_kp('peer-dev')];
      api.failKpFor.add('self');
      await connectWith(
        devices: [_device('self-dev'), _device('sibling')],
        convos: [ratchetChat()],
        members: null,
      );

      await send(ratchetChat().id, 'hi');

      expect(crypto.createdGroups, isEmpty);
    });

    test('still reaches every device over ratchet meanwhile', () async {
      api.peerDevices = const [
        AccountDevice(deviceId: 'peer-dev', x25519PubKey: [4, 5, 6]),
      ];
      api.kpsByUsername['peer'] = [_kp('peer-dev')];
      api.failKpFor.add('self');
      await connectWith(
        devices: [_device('self-dev'), _device('sibling')],
        convos: [ratchetChat()],
        members: null,
      );
      api.submittedMessages.clear();

      await send(ratchetChat().id, 'hi');

      expect(appCopiesTo()..sort(), ['peer-dev', 'sibling']);
    });

    test('builds with our devices once their packages arrive', () async {
      api.peerDevices = const [
        AccountDevice(deviceId: 'peer-dev', x25519PubKey: [4, 5, 6]),
      ];
      api.kpsByUsername['peer'] = [_kp('peer-dev')];
      api.kpsByUsername['self'] = [_kp('self-dev'), _kp('sibling')];
      await connectWith(
        devices: [_device('self-dev'), _device('sibling')],
        convos: [ratchetChat()],
        members: null,
      );

      await send(ratchetChat().id, 'hi');

      expect(welcomesTo('sibling'), hasLength(1));
    });
  });

  group('an MLS 1:1 message this device can only get from CoreCrypto later', () {
    // A peer account sorting after ours makes this device the one that rebuilds
    // at once on a broken group, so a wrongly counted failure would show.
    Conversation leaderChat() => Conversation(
          id: Conversation.oneToOneId('self-acc', 'zpeer-acc'),
          peerUsername: 'peer',
          peerAccountId: 'zpeer-acc',
          peerDeviceId: 'peer-dev',
          peerIdentityPubKey: const [],
          messages: const [],
          unreadCount: 0,
          cryptoMode: CryptoMode.mls,
        );

    var n = 0;
    Envelope inbound(String type) => Envelope(
          envelopeId: 'in-${n++}',
          version: 'v1',
          domain: 'nanb.link',
          envelopeType: type,
          conversationId: leaderChat().id,
          senderDeviceId: 'peer-dev',
          recipientAccountId: 'self-acc',
          recipientDeviceId: 'self-dev',
          ciphertext: const [1, 2, 3],
          serverTs: DateTime.utc(2026, 11, 7, 21, 4),
        );

    setUp(() async {
      api.peerAccountId = 'zpeer-acc';
      api.peerDevices = const [AccountDevice(deviceId: 'peer-dev')];
      await connectWith(
        devices: [_device('self-dev')],
        convos: [leaderChat()],
        members: {'self-dev', 'peer-dev'},
      );
    });

    Future<void> deliver(Envelope env) async {
      ws.push(env);
      await pumpEventQueue();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await pumpEventQueue();
    }

    List<ChatMessage> thread() =>
        notifier.conversations.firstWhere((c) => c.id == leaderChat().id).messages;

    Future<void> interrupted(String envelopeId) => storage.putString(
        InterruptedDecryptLog.storageKey, jsonEncode([envelopeId]));

    test('a redelivery after a restart mid-save asks for the history',
        () async {
      final env = inbound(EnvelopeType.mlsApplication);
      await interrupted(env.envelopeId);
      crypto.decryptError = const MlsUnknownException('x', 'failed to decrypt');

      await deliver(env);

      expect(await storage.getString(LostMessageRecovery.storageKey),
          contains(leaderChat().id));
    });

    test('and acks it', () async {
      final env = inbound(EnvelopeType.mlsApplication);
      await interrupted(env.envelopeId);
      crypto.decryptError = const MlsUnknownException('x', 'failed to decrypt');

      await deliver(env);

      expect(api.acked, contains(env.envelopeId));
    });

    test('an ordinary decrypt failure asks for nothing', () async {
      crypto.decryptError = const MlsUnknownException('x', 'failed to decrypt');

      await deliver(inbound(EnvelopeType.mlsApplication));

      expect(await storage.getString(LostMessageRecovery.storageKey), isNull);
    });

    test('a push that beats the reconnect catch-up waits for the backlog',
        () async {
      // MLS only opens a sender's messages roughly in order: a new one first
      // puts the queued ones out of reach.
      final older = inbound(EnvelopeType.mlsApplication);
      final newer = inbound(EnvelopeType.mlsApplication);
      supervisor.emitDropped();
      api.backlog = [older];

      await deliver(newer);
      supervisor.emitReconnected();
      await pumpEventQueue();
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(thread().map((m) => m.envelopeId),
          [older.envelopeId, newer.envelopeId]);
    });

    Future<bool> stored(String envelopeId) async =>
        (await database.loadMessages(leaderChat().id, limit: 100))
            .any((m) => m.envelopeId == envelopeId);

    test('one arriving while the history is being cleared is kept', () async {
      final db = database as _DurableDatabase;
      db.holdLoads = Completer<void>();
      final clearing = notifier.clearMessages(leaderChat().id);
      final env = inbound(EnvelopeType.mlsApplication);
      await deliver(env);

      db.holdLoads!.complete();
      await clearing;
      await pumpEventQueue();

      expect([await stored(env.envelopeId), thread().length], [true, 1]);
    });

    test('one mid-receive when history is cleared is not left half stored',
        () async {
      final db = database as _DurableDatabase;
      crypto.holdDecrypt = Completer<void>();
      final env = inbound(EnvelopeType.mlsApplication);
      ws.push(env);
      await pumpEventQueue();
      db.holdLoads = Completer<void>();
      final clearing = notifier.clearMessages(leaderChat().id);
      await pumpEventQueue();

      crypto.holdDecrypt!.complete();
      await pumpEventQueue();
      db.holdLoads!.complete();
      await clearing;
      await pumpEventQueue();

      // Either way, but the same in the thread and on disk.
      expect(thread().length, await stored(env.envelopeId) ? 1 : 0);
    });

    test('a duplicate that was never stored here asks for the history',
        () async {
      crypto.decryptError = const MlsDuplicateMessageException('dup');

      await deliver(inbound(EnvelopeType.mlsApplication));

      expect(await storage.getString(LostMessageRecovery.storageKey),
          contains(leaderChat().id));
    });

    test('giving up on an undecryptable message asks for the history',
        () async {
      crypto.decryptError = const MlsUnknownException('x', 'failed to decrypt');
      final env = inbound(EnvelopeType.mlsApplication);

      for (var i = 0; i < 5; i++) {
        await deliver(env);
      }

      expect(await storage.getString(LostMessageRecovery.storageKey),
          contains(leaderChat().id));
    });

    test('a duplicate is acked', () async {
      crypto.decryptError = const MlsDuplicateMessageException('dup');
      final env = inbound(EnvelopeType.mlsApplication);

      await deliver(env);

      expect(api.acked, contains(env.envelopeId));
    });

    test('duplicates never make the group look broken', () async {
      crypto.decryptError = const MlsDuplicateMessageException('dup');

      for (var i = 0; i < 4; i++) {
        await deliver(inbound(EnvelopeType.mlsApplication));
      }

      expect(crypto.wipedGroups, isEmpty);
    });

    test('a real decrypt failure streak still rebuilds the group', () async {
      // Guards the two tests around it: they only mean something if this rig
      // does rebuild on failures that really are failures.
      crypto.decryptError = const MlsDecryptException('wrong epoch');

      for (var i = 0; i < 4; i++) {
        await deliver(inbound(EnvelopeType.mlsApplication));
      }

      expect(crypto.wipedGroups, contains(leaderChat().id));
    });

    test('one that arrived before its commit stays on the server', () async {
      // If CoreCrypto didn't keep it, that envelope is the only copy.
      crypto.decryptError = const MlsBufferedFutureException('buffered');
      final env = inbound(EnvelopeType.mlsApplication);

      await deliver(env);

      expect(api.acked, isNot(contains(env.envelopeId)));
    });

    test('one that arrived before its commit opens on redelivery', () async {
      crypto.decryptError = const MlsBufferedFutureException('buffered');
      final env = Envelope(
        envelopeId: 'early-1',
        version: 'v1',
        domain: 'nanb.link',
        envelopeType: EnvelopeType.mlsApplication,
        conversationId: leaderChat().id,
        senderDeviceId: 'peer-dev',
        recipientAccountId: 'self-acc',
        recipientDeviceId: 'self-dev',
        ciphertext: utf8.encode('early bird'),
        serverTs: DateTime.utc(2026, 11, 7, 21, 4),
      );
      await deliver(env);
      crypto.decryptError = null;

      await deliver(env);

      expect(thread().map((m) => m.body), contains('early bird'));
    });

    test('a held message that then fails is acked, since the commit released it',
        () async {
      crypto.decryptError = const MlsBufferedFutureException('buffered');
      final env = inbound(EnvelopeType.mlsApplication);
      await deliver(env);
      crypto.decryptError = const MlsDecryptException('secret consumed');

      await deliver(env);

      expect(api.acked, contains(env.envelopeId));
    });

    test('ones that arrived before their commit never make the group look broken',
        () async {
      crypto.decryptError = const MlsBufferedFutureException('buffered');

      for (var i = 0; i < 4; i++) {
        await deliver(inbound(EnvelopeType.mlsApplication));
      }

      expect(crypto.wipedGroups, isEmpty);
    });

    test('is shown when the commit releases it', () async {
      crypto.nextDecrypt = DecryptMlsResult(
        plaintext: null,
        selfRemoved: false,
        newEpoch: 6,
        buffered: [
          BufferedMlsMessage(
              plaintext: utf8.encode('sent before the commit'),
              senderClientId: 'peer-dev'),
        ],
      );

      await deliver(inbound(EnvelopeType.mlsHandshake));

      expect(thread().map((m) => m.body), contains('sent before the commit'));
    });

    test('a released message from a stranger is not shown', () async {
      crypto.nextDecrypt = DecryptMlsResult(
        plaintext: null,
        selfRemoved: false,
        newEpoch: 6,
        buffered: [
          BufferedMlsMessage(
              plaintext: utf8.encode('hijack'), senderClientId: 'stranger-dev'),
        ],
      );

      await deliver(inbound(EnvelopeType.mlsHandshake));

      expect(thread().map((m) => m.body), isNot(contains('hijack')));
    });
  });

  group('a revoked device still in a 1:1 group', () {
    Conversation ledChat() => Conversation(
          // A peer account sorting after ours, so this account leads.
          id: Conversation.oneToOneId('self-acc', 'zpeer-acc'),
          peerUsername: 'peer',
          peerAccountId: 'zpeer-acc',
          peerDeviceId: 'peer-dev',
          peerIdentityPubKey: const [],
          messages: const [],
          unreadCount: 0,
          cryptoMode: CryptoMode.mls,
        );

    setUp(() {
      api.peerAccountId = 'zpeer-acc';
      api.peerDevices = const [AccountDevice(deviceId: 'peer-dev')];
    });

    test('is removed by the leading account', () async {
      await connectWith(
        devices: [_device('self-dev')],
        convos: [ledChat()],
        members: {'self-dev', 'peer-dev', 'old-web'},
      );

      expect(crypto.removed, ['old-web']);
    });

    test('the removal reaches the remaining devices', () async {
      await connectWith(
        devices: [_device('self-dev')],
        convos: [ledChat()],
        members: {'self-dev', 'peer-dev', 'old-web'},
      );

      expect(
        [
          for (final p in api.submittedMessages)
            if (p.envelopeType == EnvelopeType.mlsHandshake) p.recipientDeviceId,
        ],
        ['peer-dev'],
      );
    });

    test('is left to the leader by the other account', () async {
      api.peerAccountId = 'peer-acc';
      await connectWith(
        devices: [_device('self-dev')],
        convos: [_oneToOne()],
        members: {'self-dev', 'peer-dev', 'old-web'},
      );

      expect(crypto.removed, isEmpty);
    });

    test('a device the peer still has stays', () async {
      api.peerDevices = const [
        AccountDevice(deviceId: 'peer-dev'),
        AccountDevice(deviceId: 'peer-web'),
      ];
      await connectWith(
        devices: [_device('self-dev')],
        convos: [ledChat()],
        members: {'self-dev', 'peer-dev', 'peer-web'},
      );

      expect(crypto.removed, isEmpty);
    });

    test('revoking one from settings leaves a 1:1 to that single remover',
        () async {
      api.peerAccountId = 'peer-acc';
      await connectWith(
        devices: [_device('self-dev')],
        convos: [_oneToOne()],
        members: {'self-dev', 'peer-dev', 'old-web'},
      );

      await notifier.removeRevokedDeviceFromGroups('old-web');
      await pumpEventQueue();

      expect(crypto.removed, isEmpty);
    });
  });

  group('a ratchet message from another device whose chain restarted', () {
    Conversation ratchetChat() => Conversation(
          id: Conversation.oneToOneId('self-acc', 'peer-acc'),
          peerUsername: 'peer',
          peerAccountId: 'peer-acc',
          peerDeviceId: 'peer-dev',
          peerIdentityPubKey: const [],
          peerX25519PubKey: const [4, 5, 6],
          messages: const [],
          unreadCount: 0,
          cryptoMode: CryptoMode.ratchet,
        );

    Envelope fromSibling() => Envelope(
          envelopeId: 'sib-1',
          version: 'v1',
          domain: 'nanb.link',
          envelopeType: EnvelopeType.textLegacy,
          conversationId: ratchetChat().id,
          senderDeviceId: 'sibling',
          recipientAccountId: 'self-acc',
          recipientDeviceId: 'self-dev',
          ciphertext: utf8.encode('from my other phone'),
          serverTs: DateTime.utc(2026, 11, 7, 21, 3, 36),
        );

    test('is shown instead of dropped', () async {
      // We still hold that device's chain from an earlier ratchet period.
      api.peerDevices = const [AccountDevice(deviceId: 'peer-dev')];
      await connectWith(
        devices: [_device('self-dev'), _device('sibling')],
        convos: [ratchetChat()],
        members: null,
      );
      await database.saveConversationCryptoState(ConversationCryptoState(
        conversationId: ratchetChat().id,
        sendCounter: 3,
        sendChainKey: List<int>.filled(32, 1),
        recvCounter: 5,
        recvChainKey: List<int>.filled(32, 2),
        peerDeviceId: 'sibling',
      ));
      crypto.failAdvancedChains = true;

      ws.push(fromSibling());
      await pumpEventQueue();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await pumpEventQueue();

      final bodies = notifier.conversations
          .firstWhere((c) => c.id == ratchetChat().id)
          .messages
          .map((m) => m.body);
      expect(bodies, contains('from my other phone'));
    });

    test('keeps our send chain to that device', () async {
      api.peerDevices = const [AccountDevice(deviceId: 'peer-dev')];
      await connectWith(
        devices: [_device('self-dev'), _device('sibling')],
        convos: [ratchetChat()],
        members: null,
      );
      await database.saveConversationCryptoState(ConversationCryptoState(
        conversationId: ratchetChat().id,
        sendCounter: 3,
        sendChainKey: List<int>.filled(32, 1),
        recvCounter: 5,
        recvChainKey: List<int>.filled(32, 2),
        peerDeviceId: 'sibling',
      ));
      crypto.failAdvancedChains = true;

      ws.push(fromSibling());
      await pumpEventQueue();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await pumpEventQueue();

      final state = await database.loadConversationCryptoState(
          ratchetChat().id,
          peerDeviceId: 'sibling');
      expect(state!.sendCounter, 3);
    });
  });
}
