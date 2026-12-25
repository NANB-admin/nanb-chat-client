import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:nanb_chat/core/crypto/crypto_bridge.dart';
import 'package:nanb_chat/core/db/app_database.dart';
import 'package:nanb_chat/core/models/jwt_session.dart';
import 'package:nanb_chat/core/network/api_client.dart';
import 'package:nanb_chat/core/network/ws_client.dart';
import 'package:nanb_chat/core/network/ws_reconnect_supervisor.dart';
import 'package:nanb_chat/core/push/notification_permission_gate.dart';
import 'package:nanb_chat/core/push/push_token_provider.dart';
import 'package:nanb_chat/core/push/push_token_registrar.dart';
import 'package:nanb_chat/core/secure_storage/secure_storage.dart';
import 'package:nanb_chat/features/chat/conversations_notifier.dart';
import 'package:nanb_chat/features/chat/media_pipeline.dart';
import 'package:nanb_chat/features/chat/services/history_expectation_store.dart';
import 'package:nanb_chat/features/chat/pending_upload_staging.dart';
import 'package:nanb_chat/features/chat/video/video_thumbnail_loader.dart';
import 'package:nanb_chat/features/onboarding/session_repository.dart';

class _MockApi extends Mock implements ApiClient {}

class _MockWs extends Mock implements WsClient {}

class _MockSupervisor extends Mock implements WsReconnectSupervisor {}

class _MockCrypto extends Mock implements CryptoBridge {}

class _MockMedia extends Mock implements MediaPipeline {}

class _MockThumbs extends Mock implements VideoThumbnailLoader {}

const _session = JwtSession(
  accountId: 'acc',
  deviceId: 'dev',
  jwt: 'jwt',
  username: 'me',
);

void main() {
  late SecureStorageInMemory storage;
  late ConversationsNotifier notifier;

  setUp(() {
    storage = SecureStorageInMemory();
    final ws = _MockWs();
    final supervisor = _MockSupervisor();
    when(ws.disconnect).thenAnswer((_) async {});
    when(supervisor.stop).thenAnswer((_) async {});
    notifier = ConversationsNotifier(
      apiClient: _MockApi(),
      wsClient: ws,
      supervisor: supervisor,
      crypto: _MockCrypto(),
      sessions: SessionRepository(storage),
      database: AppDatabaseInMemory(),
      secureStorage: storage,
      media: _MockMedia(),
      pushRegistrar: PushTokenRegistrar(
        api: _MockApi(),
        provider: PushTokenProviderStub(),
      ),
      notificationPermissionGate: NotificationPermissionGate(
        seam: NotificationPermissionSeamStub(),
        storage: storage,
      ),
      videoThumbnailLoader: _MockThumbs(),
      pendingUploadStaging: PendingUploadStagingInMemory(),
    );
  });

  Future<void> startLinkedDevice() async {
    await HistoryExpectationStore(storage).expect();
    await SessionRepository(storage).save(_session);
    await notifier.preloadFromDisk();
  }

  test('a freshly linked device waits for its history', () async {
    await startLinkedDevice();

    expect(notifier.awaitingHistory, isTrue);
  });

  test('a device that did not just link does not wait', () async {
    await SessionRepository(storage).save(_session);

    await notifier.preloadFromDisk();

    expect(notifier.awaitingHistory, isFalse);
  });

  test('stopAwaitingHistory ends the wait', () async {
    await startLinkedDevice();

    notifier.stopAwaitingHistory();

    expect(notifier.awaitingHistory, isFalse);
  });

  test('stopAwaitingHistory is remembered across restarts', () async {
    await startLinkedDevice();

    notifier.stopAwaitingHistory();
    await pumpEventQueue();
    final restarted = HistoryExpectationStore(storage);
    await restarted.load();

    expect(restarted.pending, isFalse);
  });

  test('an account switch forgets that history was expected', () async {
    await startLinkedDevice();

    await notifier.resetForAccountSwitch();

    expect(notifier.awaitingHistory, isFalse);
  });

  test('an account switch forgets the history auto-request state', () async {
    await storage.putString(
        ConversationsNotifier.historyAutoRequestKey, '{"startedMs":1}');

    await notifier.resetForAccountSwitch();

    expect(
        await storage.getString(ConversationsNotifier.historyAutoRequestKey),
        isNull);
  });
}
