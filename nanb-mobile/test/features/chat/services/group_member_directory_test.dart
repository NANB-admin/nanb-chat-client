import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:nanb_chat/core/models/account.dart';
import 'package:nanb_chat/core/network/api_client.dart';
import 'package:nanb_chat/features/chat/services/device_cache.dart';
import 'package:nanb_chat/features/chat/services/group_member_directory.dart';

class _MockApi extends Mock implements ApiClient {}

Account _account(Map<String, int> devices) => Account(
      accountId: 'sam-acc',
      username: 'sam',
      identityPubKey: const [1],
      x25519PubKey: const [9],
      devices: [
        for (final d in devices.entries)
          AccountDevice(deviceId: d.key, x25519PubKey: [d.value]),
      ],
    );

void main() {
  late _MockApi api;
  late GroupMemberDirectory directory;
  late Account account;

  setUp(() {
    api = _MockApi();
    account = _account({'phone': 9, 'web': 7});
    when(() => api.lookupAccount('sam')).thenAnswer((_) async => account);
    directory = GroupMemberDirectory(api: api, cache: DeviceCache(api: api));
  });

  Future<List<int>> key(String deviceId) =>
      directory.deviceKey('sam-acc', 'sam', deviceId);

  test("answers with the device's own key", () async {
    expect(await key('web'), [7]);
  });

  test('looks an account up once for its devices', () async {
    await key('phone');
    await key('web');

    verify(() => api.lookupAccount('sam')).called(1);
  });

  test('concurrent asks share one lookup', () async {
    await Future.wait([key('phone'), key('web')]);

    verify(() => api.lookupAccount('sam')).called(1);
  });

  test('looks again for a device linked since the last lookup', () async {
    account = _account({'phone': 9});
    var now = DateTime.utc(2026);
    directory = GroupMemberDirectory(
        api: api, cache: DeviceCache(api: api), now: () => now);
    await key('phone');
    account = _account({'phone': 9, 'web': 7});
    now = now.add(GroupMemberDirectory.retryAfter);

    expect(await key('web'), [7]);
  });

  test('is empty when the lookup fails', () async {
    when(() => api.lookupAccount('sam')).thenThrow(StateError('offline'));

    expect(await key('web'), isEmpty);
  });
}
