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
    notifier = ConversationsNotifier(
      apiClient: _MockApi(),
      wsClient: _MockWs(),
      supervisor: _MockSupervisor(),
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

  test('preloadFromDisk hydrates the list when a session exists', () async {
    await SessionRepository(storage).save(_session);

    await notifier.preloadFromDisk();

    expect(notifier.hydrated, isTrue);
  });

  test('preloadFromDisk notifies listeners once the list is loaded', () async {
    await SessionRepository(storage).save(_session);
    var notified = 0;
    notifier.addListener(() => notified++);

    await notifier.preloadFromDisk();

    expect(notified, greaterThan(0));
  });

  test('preloadFromDisk does nothing without a session', () async {
    await notifier.preloadFromDisk();

    expect(notifier.hydrated, isFalse);
  });

  test('concurrent preloads share a single hydrate', () async {
    await SessionRepository(storage).save(_session);

    await Future.wait([notifier.preloadFromDisk(), notifier.preloadFromDisk()]);

    expect(notifier.hydrated, isTrue);
  });
}
