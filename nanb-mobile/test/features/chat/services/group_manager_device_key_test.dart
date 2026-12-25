import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:nanb_chat/core/crypto/add_member_result.dart';
import 'package:nanb_chat/core/crypto/crypto_bridge.dart';
import 'package:nanb_chat/core/models/account.dart';
import 'package:nanb_chat/core/models/jwt_session.dart';
import 'package:nanb_chat/core/network/api_client.dart';
import 'package:nanb_chat/core/secure_storage/secure_storage.dart';
import 'package:nanb_chat/features/chat/models/group_member.dart';
import 'package:nanb_chat/features/chat/models/member_seed.dart';
import 'package:nanb_chat/features/chat/services/group_manager.dart';
import 'package:nanb_chat/features/onboarding/session_repository.dart';

import 'topic_test_host.dart';

class _MockApi extends Mock implements ApiClient {}

class _MockCrypto extends Mock implements CryptoBridge {}

MemberSeed _seed(String name) => MemberSeed(
      accountId: '$name-acc',
      username: name,
      deviceId: '$name-phone',
      identityPubKey: const [1],
      x25519PubKey: const [9],
    );

void main() {
  late _MockApi api;
  late _MockCrypto crypto;
  late TopicTestHost host;
  late GroupManager manager;

  setUpAll(() => registerFallbackValue(SubmitMessagePayload(
        conversationId: '',
        envelopeType: '',
        recipientAccountId: '',
        recipientDeviceId: '',
        ciphertext: [],
      )));

  setUp(() async {
    api = _MockApi();
    crypto = _MockCrypto();
    host = TopicTestHost(group: true);
    final sessions = SessionRepository(SecureStorageInMemory());
    await sessions.save(const JwtSession(
        accountId: 'me', deviceId: 'dev-me', jwt: 'j', username: 'me'));
    when(() => api.lookupAccount('me')).thenAnswer((_) async => const Account(
        accountId: 'me', username: 'me', identityPubKey: [1]));
    when(() => api.lookupDeviceKeyPackages(any())).thenAnswer((i) async {
      final name = i.positionalArguments.first as String;
      return [
        DeviceKeyPackageResult(deviceId: '$name-web', keyPackage: const [3]),
      ];
    });
    when(() => api.submitMessage(any())).thenAnswer((_) async =>
        SubmitMessageResult(envelopeId: 'e', serverTs: DateTime.utc(2026)));
    when(() => crypto.createGroup(
            conversationId: any(named: 'conversationId')))
        .thenAnswer((_) async => 'g');
    when(() => crypto.addMembers(
            groupId: any(named: 'groupId'),
            peerKeyPackages: any(named: 'peerKeyPackages')))
        .thenAnswer((_) async =>
            const AddMemberResult(welcome: [1], commit: [2]));
    when(() => crypto.currentEpoch(any())).thenAnswer((_) async => 1);
    when(() => crypto.encrypt(
            groupId: any(named: 'groupId'),
            plaintext: any(named: 'plaintext')))
        .thenAnswer((_) async => [4]);
    manager = GroupManager(
      host: host,
      crypto: crypto,
      api: api,
      sessions: sessions,
      myDeviceList: () async => const [],
      recordPeerDisplayName: (_) {},
      contentTtlSeconds: () => null,
      deviceKey: (_, __, deviceId) async =>
          deviceId.endsWith('-web') ? const [7] : const [],
    );
  });

  List<int> keyOf(Iterable<GroupMember> members, String deviceId) =>
      members.firstWhere((m) => m.deviceId == deviceId).x25519PubKey;

  test("a new group stores each invitee device's own key", () async {
    await manager.createGroup(
        groupName: 'g',
        selfUsername: 'me',
        initialMembers: [_seed('bob'), _seed('sam')]);

    expect(keyOf(host.convo.members, 'sam-web'), [7]);
  });

  test("an added member's device is stored with its own key", () async {
    await manager.addMemberToGroup(
        conversationId: host.convo.id, newMember: _seed('sam'));

    expect(keyOf(host.convo.members, 'sam-web'), [7]);
  });
}
