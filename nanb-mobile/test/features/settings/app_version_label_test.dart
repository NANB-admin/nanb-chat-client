import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/settings/app_version_label.dart';
import 'package:package_info_plus/package_info_plus.dart';

PackageInfo _info(String version, String build) => PackageInfo(
      appName: 'NANb Chat',
      packageName: 'us.nanb.chat',
      version: version,
      buildNumber: build,
    );

void main() {
  test('a phone shows the platform version and build', () async {
    final label = AppVersionLabel(
      isWeb: false,
      platformInfo: () async => _info('1.0.0', '57'),
    );

    expect(await label.load(), 'v1.0.0 (57)');
  });

  test('the web build shows the version its host serves', () async {
    final label = AppVersionLabel(
      isWeb: true,
      platformInfo: () async => _info('', ''),
      webVersion: () async => (version: '1.0.0', build: '57'),
    );

    expect(await label.load(), 'v1.0.0 (57)');
  });

  test('an unreadable version shows nothing rather than failing', () async {
    final label = AppVersionLabel(
      isWeb: false,
      platformInfo: () async => throw StateError('no plugin'),
    );

    expect(await label.load(), '');
  });
}
