import 'web_file_picker_base.dart';

/// Only the browser has this picker; mobile uses the platform pickers.
Future<List<PickedBrowserFile>> pickBrowserFiles({
  String accept = '',
  bool multiple = false,
}) async =>
    throw UnsupportedError('pickBrowserFiles is only available in a browser');
