import 'api_client.dart';

/// Claims several KeyPackages of ONE of this account's other devices in a
/// single call (GET /accounts/me/devices/{deviceId}/key-packages?count=N).
///
/// Separate from [ApiClient] so the many test fakes implementing that interface
/// don't all need it: callers check `api is OwnDeviceKeyPackageClaimer` and fall
/// back to [ApiClient.lookupDeviceKeyPackages] when it isn't, or when the server
/// predates the route (404).
abstract interface class OwnDeviceKeyPackageClaimer {
  /// Up to [count] packages of [deviceId] (server caps it). Fewer, or none,
  /// when the device has fewer. Throws [ApiError] on failure.
  Future<List<DeviceKeyPackageResult>> claimOwnDeviceKeyPackages(
      String deviceId, int count);
}
