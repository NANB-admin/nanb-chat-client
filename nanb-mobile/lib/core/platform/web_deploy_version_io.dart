/// Not a browser: there is no deployed web build to compare against.
Future<String?> fetchDeployedBuild() async => null;

/// Not a browser: the platform reports the version instead.
Future<({String version, String build})?> fetchDeployedVersion() async => null;

/// Not a browser: nothing to reload.
void reloadPage() {}
