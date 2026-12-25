/// Not a browser: callers use the native gallery / file-opener paths.
Future<bool> saveBytesAsDownload(List<int> bytes, String filename) async =>
    false;
