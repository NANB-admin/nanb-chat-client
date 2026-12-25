import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../core/platform/web_deploy_version.dart';

/// The running app's version for display, e.g. "v1.0.0 (57)".
///
/// Phones ask the platform (package_info_plus). The web build reads its own
/// host's `version.json` instead: package_info_plus's lookup never runs there,
/// which left the About screen's version blank.
class AppVersionLabel {
  AppVersionLabel({
    bool? isWeb,
    Future<PackageInfo> Function()? platformInfo,
    Future<({String version, String build})?> Function()? webVersion,
  })  : _isWeb = isWeb ?? kIsWeb,
        _platformInfo = platformInfo ?? PackageInfo.fromPlatform,
        _webVersion = webVersion ?? fetchDeployedVersion;

  final bool _isWeb;
  final Future<PackageInfo> Function() _platformInfo;
  final Future<({String version, String build})?> Function() _webVersion;

  /// The label, or '' when the version can't be read. Never throws.
  Future<String> load() async {
    try {
      if (_isWeb) {
        final v = await _webVersion();
        return v == null ? '' : _format(v.version, v.build);
      }
      final info = await _platformInfo();
      return _format(info.version, info.buildNumber);
    } catch (_) {
      return '';
    }
  }

  static String _format(String version, String build) {
    if (version.isEmpty) return '';
    return build.isEmpty ? 'v$version' : 'v$version ($build)';
  }
}
