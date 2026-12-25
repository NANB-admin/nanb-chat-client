import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/models/conversation.dart';
import 'package:nanb_chat/features/chat/models/conversation_kind.dart';
import 'package:nanb_chat/features/chat/models/crypto_mode.dart';
import 'package:nanb_chat/features/chat/models/group_member.dart';
import 'package:nanb_chat/features/chat/models/group_roster_decision.dart';
import 'package:nanb_chat/features/chat/models/system_event.dart';
import 'package:nanb_chat/features/chat/services/group_roster_authority.dart';

const _gid = 'group:g1';

GroupMember _m(String acc, String dev, {bool admin = false}) => GroupMember(
      accountId: acc,
      username: '@$acc',
      deviceId: dev,
      identityPubKey: const [1],
      x25519PubKey: const [2],
      isAdmin: admin,
      isSelf: false,
    );

GroupInfoMember _gi(String acc, String dev, {bool admin = false}) =>
    GroupInfoMember(
      accountId: acc,
      username: '@$acc',
      deviceId: dev,
      identityPubKey: const [1],
      x25519PubKey: const [2],
      isAdmin: admin,
    );

Conversation _group(List<GroupMember> members) => Conversation(
      id: _gid,
      peerUsername: '',
      peerAccountId: '',
      peerDeviceId: '',
      peerIdentityPubKey: const [],
      messages: const [],
      unreadCount: 0,
      kind: ConversationKind.group,
      groupName: 'G',
      members: members,
      cryptoMode: CryptoMode.mls,
    );

SystemEvent _ev(List<GroupInfoMember> roster) =>
    SystemEvent.groupInfo(groupName: 'X', epoch: 5, members: roster);

void main() {
  late Set<String> mls;
  late bool mlsDown;
  late GroupRosterAuthority authority;

  setUp(() {
    mls = {};
    mlsDown = false;
    authority = GroupRosterAuthority(mlsMemberDeviceIds: (_) async {
      if (mlsDown) throw StateError('mls down');
      return mls;
    });
  });

  Future<GroupRosterDecision> run(
          Conversation c, String sender, List<GroupInfoMember> roster) =>
      authority.evaluate(
          convo: c,
          senderDeviceId: sender,
          selfAccountId: 'me',
          event: _ev(roster));

  final established = _group([
    _m('admin', 'admin-1', admin: true),
    _m('admin', 'admin-2'),
    _m('bob', 'bob-1'),
    _m('me', 'me-1'),
  ]);

  group('established group', () {
    test('an admin device may apply a full roster', () async {
      final d = await run(established, 'admin-1',
          [_gi('admin', 'admin-1', admin: true), _gi('bob', 'bob-1')]);
      expect(d.verdict, GroupRosterVerdict.applyFull);
    });

    test("an admin's other (non-admin-row) device is still an admin", () async {
      final d = await run(established, 'admin-2',
          [_gi('admin', 'admin-1', admin: true), _gi('bob', 'bob-1')]);
      expect(d.verdict, GroupRosterVerdict.applyFull);
    });

    test('a non-admin cannot make themselves admin', () async {
      final d = await run(established, 'bob-1', [
        _gi('admin', 'admin-1', admin: true),
        _gi('bob', 'bob-1', admin: true),
      ]);
      expect(d.accepted, isFalse);
    });

    test('a non-admin cannot remove other members', () async {
      final d = await run(established, 'bob-1', [_gi('bob', 'bob-1')]);
      expect(d.accepted, isFalse);
    });

    test('a non-admin cannot add another account', () async {
      final d = await run(
          established, 'bob-1', [_gi('bob', 'bob-1'), _gi('mallory', 'mal-1')]);
      expect(d.accepted, isFalse);
    });

    test('a non-admin may add a new device of its own account', () async {
      final d = await run(
          established, 'bob-1', [_gi('bob', 'bob-1'), _gi('bob', 'bob-2')]);
      expect(d.verdict, GroupRosterVerdict.applyOwnDeviceAdditions);
    });

    test('own-device addition keeps every existing row', () async {
      final d = await run(
          established, 'bob-1', [_gi('bob', 'bob-1'), _gi('bob', 'bob-2')]);
      expect(d.roster.map((m) => m.deviceId),
          ['admin-1', 'admin-2', 'bob-1', 'me-1', 'bob-2']);
    });

    test('own-device addition cannot carry the admin flag', () async {
      final d = await run(established, 'bob-1',
          [_gi('bob', 'bob-1'), _gi('bob', 'bob-2', admin: true)]);
      expect(d.roster.last.isAdmin, isFalse);
    });

    test('a device unknown to the roster is rejected', () async {
      final d = await run(established, 'stranger-1',
          [_gi('stranger', 'stranger-1', admin: true)]);
      expect(d.accepted, isFalse);
    });

    test('a roster cannot land on a 1:1 conversation', () async {
      final oneToOne = Conversation(
        id: 'peer-convo',
        peerUsername: '@bob',
        peerAccountId: 'bob',
        peerDeviceId: 'bob-1',
        peerIdentityPubKey: const [],
        messages: const [],
        unreadCount: 0,
      );
      final d =
          await run(oneToOne, 'bob-1', [_gi('bob', 'bob-1', admin: true)]);
      expect(d.accepted, isFalse);
    });
  });

  group('MLS membership', () {
    test('rows for devices outside the MLS group are dropped', () async {
      mls = {'admin-1', 'bob-1'};
      final d = await run(established, 'admin-1', [
        _gi('admin', 'admin-1', admin: true),
        _gi('bob', 'bob-1'),
        _gi('ghost', 'ghost-1'),
      ]);
      expect(d.roster.map((m) => m.deviceId), ['admin-1', 'bob-1']);
    });

    test('an unavailable MLS state does not block a legitimate roster',
        () async {
      mlsDown = true;
      final d = await run(established, 'admin-1',
          [_gi('admin', 'admin-1', admin: true), _gi('bob', 'bob-1')]);
      expect(d.verdict, GroupRosterVerdict.applyFull);
    });
  });

  group('first roster for a freshly joined group', () {
    final fresh = _group(const []);

    test("the creator's first roster (names itself admin) is accepted",
        () async {
      final d = await run(fresh, 'admin-1', [
        _gi('admin', 'admin-1', admin: true),
        _gi('me', 'me-1'),
      ]);
      expect(d.verdict, GroupRosterVerdict.applyFull);
    });

    test('a first roster from an own device is accepted', () async {
      final d = await run(fresh, 'me-2',
          [_gi('admin', 'admin-1', admin: true), _gi('me', 'me-2')]);
      expect(d.verdict, GroupRosterVerdict.applyFull);
    });

    test('a first roster from a non-admin, non-own sender is rejected',
        () async {
      final d = await run(fresh, 'bob-1', [
        _gi('admin', 'admin-1', admin: true),
        _gi('bob', 'bob-1'),
        _gi('me', 'me-1'),
      ]);
      expect(d.accepted, isFalse);
    });

    test('a first roster that omits its own sender is rejected', () async {
      final d = await run(fresh, 'admin-1', [_gi('me', 'me-1')]);
      expect(d.accepted, isFalse);
    });

    test('a 1:1 stub under a group id accepts the creator roster', () async {
      final stub = Conversation(
        id: _gid,
        peerUsername: '@x',
        peerAccountId: 'x',
        peerDeviceId: 'x-1',
        peerIdentityPubKey: const [],
        messages: const [],
        unreadCount: 0,
      );
      final d = await run(stub, 'admin-1',
          [_gi('admin', 'admin-1', admin: true), _gi('me', 'me-1')]);
      expect(d.verdict, GroupRosterVerdict.applyFull);
    });
  });
}
