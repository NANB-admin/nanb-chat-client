import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/services/dead_member_finder.dart';

List<String> _find({
  Set<String> members = const {'a1', 'a2', 'b1', 'old-web'},
  Set<String> mine = const {'a1', 'a2'},
  Set<String> peer = const {'b1'},
  String me = 'a1',
  String myAccount = 'acc-a',
  String peerAccount = 'acc-b',
}) =>
    DeadMemberFinder.find(
      memberDeviceIds: members,
      myDeviceIds: mine,
      peerDeviceIds: peer,
      myDeviceId: me,
      myAccountId: myAccount,
      peerAccountId: peerAccount,
    );

void main() {
  test("the leader account's lowest device removes a member nobody owns", () {
    expect(_find(), ['old-web']);
  });

  test("another of the leader's devices leaves it to the lowest one", () {
    expect(_find(me: 'a2'), isEmpty);
  });

  test('the follower account never removes, so removals cannot collide', () {
    expect(_find(myAccount: 'acc-z'), isEmpty);
  });

  test('without a peer directory nothing is removed', () {
    expect(_find(peer: const {}), isEmpty);
  });

  test('a group of only live devices has nothing to remove', () {
    expect(_find(members: const {'a1', 'a2', 'b1'}), isEmpty);
  });

  test('a device the peer still has is not removed', () {
    expect(_find(peer: const {'b1', 'old-web'}), isEmpty);
  });
}
