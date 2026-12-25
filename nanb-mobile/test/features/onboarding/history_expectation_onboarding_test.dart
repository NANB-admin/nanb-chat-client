import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:nanb_chat/core/crypto/crypto_bridge.dart';
import 'package:nanb_chat/core/models/jwt_session.dart';
import 'package:nanb_chat/core/network/api_client.dart';
import 'package:nanb_chat/core/secure_storage/secure_storage.dart';
import 'package:nanb_chat/features/chat/services/history_expectation_store.dart';
import 'package:nanb_chat/features/onboarding/device_link_notifier.dart';
import 'package:nanb_chat/features/onboarding/recovery_phrase.dart';
import 'package:nanb_chat/features/onboarding/recovery_phrase_storage.dart';
import 'package:nanb_chat/features/onboarding/restore_notifier.dart';
import 'package:nanb_chat/features/onboarding/session_repository.dart';

class _MockApi extends Mock implements ApiClient {}

class _MockCrypto extends Mock implements CryptoBridge {}

void main() {
  final identity = IdentityHandle(
    id: 'h',
    publicKey: List<int>.filled(32, 7),
    x25519PublicKey: List<int>.filled(32, 9),
  );

  late _MockApi api;
  late _MockCrypto crypto;
  late SecureStorageInMemory storage;
  late HistoryExpectationStore history;

  setUpAll(() {
    registerFallbackValue(identity);
    registerFallbackValue(<int>[]);
    registerFallbackValue(<List<int>>[]);
  });

  setUp(() {
    api = _MockApi();
    crypto = _MockCrypto();
    storage = SecureStorageInMemory();
    history = HistoryExpectationStore(storage);
    when(() => crypto.generateIdentity(seed: any(named: 'seed')))
        .thenAnswer((_) async => identity);
    when(() => crypto.currentIdentity()).thenAnswer((_) async => identity);
    when(() => crypto.signWithIdentity(any(), any()))
        .thenAnswer((_) async => List<int>.filled(64, 1));
  });

  Future<void> restore({required bool keepOtherDevices}) async {
    when(() => api.requestRestoreChallenge(username: any(named: 'username')))
        .thenAnswer((_) async =>
            ChallengeReply(challenge: const [1], expiresAt: DateTime(2027)));
    when(() => api.submitRestoreSession(
          username: any(named: 'username'),
          identityPubKey: any(named: 'identityPubKey'),
          challenge: any(named: 'challenge'),
          signature: any(named: 'signature'),
          devicePubKey: any(named: 'devicePubKey'),
          x25519PubKey: any(named: 'x25519PubKey'),
          keepOtherDevices: any(named: 'keepOtherDevices'),
        )).thenAnswer((_) async => const JwtSession(
        accountId: 'a', deviceId: 'd', jwt: 'j', username: 'u'));
    await RestoreNotifier(
      apiClient: api,
      crypto: crypto,
      sessions: SessionRepository(storage),
      phraseStorage: RecoveryPhraseStorage(storage),
      historyExpectation: history,
    ).restoreFromPhrase(
      username: 'u',
      phrase: RecoveryPhrase.generate(),
      keepOtherDevices: keepOtherDevices,
    );
  }

  test('recovery that keeps other devices expects history', () async {
    await restore(keepOtherDevices: true);
    await history.load();

    expect(history.pending, isTrue);
  });

  test('recovery that replaces other devices expects none', () async {
    await history.expect();

    await restore(keepOtherDevices: false);
    await history.load();

    expect(history.pending, isFalse);
  });

  test('a newly linked device expects history', () async {
    when(() => api.requestChallenge(
          username: any(named: 'username'),
          deviceId: any(named: 'deviceId'),
        )).thenAnswer(
        (_) async => ChallengeReply(challenge: const [1], expiresAt: DateTime(2027)));
    when(() => api.submitSession(
          username: any(named: 'username'),
          deviceId: any(named: 'deviceId'),
          challenge: any(named: 'challenge'),
          signature: any(named: 'signature'),
        )).thenAnswer((_) async => const JwtSession(
        accountId: '', deviceId: '', jwt: 'j', username: ''));

    await DeviceLinkNotifier(
      apiClient: api,
      crypto: crypto,
      sessions: SessionRepository(storage),
      historyExpectation: history,
    ).completeClaim(const PendingDevice(
        linked: true, accountId: 'a', deviceId: 'd', username: 'u'));
    await history.load();

    expect(history.pending, isTrue);
  });
}
