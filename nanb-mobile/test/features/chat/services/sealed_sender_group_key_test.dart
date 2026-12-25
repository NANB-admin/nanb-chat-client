import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:nanb_chat/core/crypto/crypto_bridge.dart';
import 'package:nanb_chat/core/crypto/sealed_envelope.dart';
import 'package:nanb_chat/core/models/envelope.dart';
import 'package:nanb_chat/core/network/api_client.dart';
import 'package:nanb_chat/core/secure_storage/secure_storage.dart';
import 'package:nanb_chat/features/chat/models/conversation.dart';
import 'package:nanb_chat/features/chat/models/conversation_kind.dart';
import 'package:nanb_chat/features/chat/models/group_member.dart';
import 'package:nanb_chat/features/chat/services/sealed_sender.dart';
import 'package:nanb_chat/features/onboarding/session_repository.dart';

class _MockApi extends Mock implements ApiClient {}

class _MockCrypto extends Mock implements CryptoBridge {}

/// The row holds the wrong (account) key, as groups made by older builds do.
const _group = Conversation(
  id: 'group:g',
  peerUsername: '',
  peerAccountId: '',
  peerDeviceId: '',
  peerIdentityPubKey: [],
  messages: [],
  unreadCount: 0,
  kind: ConversationKind.group,
  members: [
    GroupMember(
      accountId: 'sam-acc',
      username: 'sam',
      deviceId: 'web',
      identityPubKey: [1],
      x25519PubKey: [
        1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, //
        1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
      ],
      isAdmin: false,
      isSelf: false,
    ),
  ],
);

final _payload = SubmitMessagePayload(
  conversationId: 'group:g',
  envelopeType: EnvelopeType.mlsApplication,
  recipientAccountId: 'sam-acc',
  recipientDeviceId: 'web',
  ciphertext: [5],
);

SealedSender _sender(List<int> directoryKey) => SealedSender(
      crypto: _MockCrypto(),
      api: _MockApi(),
      sessions: SessionRepository(SecureStorageInMemory()),
      secureStorage: SecureStorageInMemory(),
      conversation: (_) => _group,
      peerDevices: (_) => const [],
      myDevices: () => const [],
      warmDeviceCaches: (_) async {},
      x25519ForSender: (_, __) => const [],
      groupMemberKey: (_) async => directoryKey,
      sendControl: (_, __) async {},
      sealedEnabled: () => true,
      unauthEnabled: () => false,
    );

void main() {
  test("seals to the device's own key, not the stored row's", () async {
    final pair = await X25519().newKeyPair();
    final public = (await pair.extractPublicKey()).bytes;

    final sealed = await _sender(public).seal(_payload);

    final opened = await SealedEnvelope().open(
        recipientX25519PrivKey: await pair.extractPrivateKeyBytes(),
        sealed: sealed.ciphertext);
    expect(opened, isNotEmpty);
  });

  test('sends unsealed when the device key is unknown', () async {
    final sent = await _sender(const []).seal(_payload);

    expect(sent.envelopeType, EnvelopeType.mlsApplication);
  });
}
