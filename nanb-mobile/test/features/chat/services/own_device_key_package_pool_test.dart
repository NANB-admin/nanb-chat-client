import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/models/api_error.dart';
import 'package:nanb_chat/core/network/api_client.dart';
import 'package:nanb_chat/features/chat/services/own_device_key_package_pool.dart';

DeviceKeyPackageResult _kp(String deviceId) =>
    DeviceKeyPackageResult(deviceId: deviceId, keyPackage: deviceId.codeUnits);

void main() {
  late int lookups;
  late List<(String, int)> claims;
  late List<DeviceKeyPackageResult> lookupResult;

  Future<List<DeviceKeyPackageResult>> lookupAll(String _) async {
    lookups++;
    return lookupResult;
  }

  Future<List<DeviceKeyPackageResult>> claim(String deviceId, int count) async {
    claims.add((deviceId, count));
    return [for (var i = 0; i < count; i++) _kp(deviceId)];
  }

  Future<List<DeviceKeyPackageResult>> claimNotFound(String _, int _) async =>
      throw const ApiError(code: 'unknown', message: '', statusCode: 404);

  Future<List<DeviceKeyPackageResult>> claimServerError(String _, int _) async =>
      throw const ApiError(code: 'internal', message: '', statusCode: 500);

  setUp(() {
    lookups = 0;
    claims = [];
    lookupResult = [_kp('web'), _kp('phone')];
  });

  test('claims the needed count of each device', () async {
    final pool = OwnDeviceKeyPackagePool(lookupAll: lookupAll, claim: claim);

    final got = await pool.take(username: 'me', needed: {'web': 3});

    expect(got['web'], hasLength(3));
  });

  test('a claim makes no per-account lookups', () async {
    final pool = OwnDeviceKeyPackagePool(lookupAll: lookupAll, claim: claim);

    await pool.take(username: 'me', needed: {'web': 3});

    expect(lookups, 0);
  });

  test('falls back to lookups when the server has no claim route', () async {
    final pool =
        OwnDeviceKeyPackagePool(lookupAll: lookupAll, claim: claimNotFound);

    final got = await pool.take(username: 'me', needed: {'web': 2});

    expect(got['web'], hasLength(2));
  });

  test('stops trying the claim route after it was missing once', () async {
    var claimTries = 0;
    final pool = OwnDeviceKeyPackagePool(
      lookupAll: lookupAll,
      claim: (d, c) {
        claimTries++;
        return claimNotFound(d, c);
      },
    );

    await pool.take(username: 'me', needed: {'web': 1});
    await pool.take(username: 'me', needed: {'web': 1});

    expect(claimTries, 1);
  });

  test('a claim failure other than a missing route is rethrown', () async {
    final pool =
        OwnDeviceKeyPackagePool(lookupAll: lookupAll, claim: claimServerError);

    expect(pool.take(username: 'me', needed: {'web': 1}),
        throwsA(isA<ApiError>()));
  });

  test('uses lookups when no claim function is given', () async {
    final pool = OwnDeviceKeyPackagePool(lookupAll: lookupAll);

    final got = await pool.take(username: 'me', needed: {'web': 2});

    expect((got['web']?.length, lookups), (2, 2));
  });

  test('lookups keep only the devices that are needed', () async {
    final pool = OwnDeviceKeyPackagePool(lookupAll: lookupAll);

    final got = await pool.take(username: 'me', needed: {'web': 1});

    expect(got.keys, ['web']);
  });

  test('lookups stop once the needed device has run dry', () async {
    lookupResult = [_kp('phone')];
    final pool = OwnDeviceKeyPackagePool(lookupAll: lookupAll);

    await pool.take(username: 'me', needed: {'web': 10});

    expect(lookups, OwnDeviceKeyPackagePool.fallbackParallelism);
  });
}
