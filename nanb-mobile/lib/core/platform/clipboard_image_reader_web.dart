import 'dart:typed_data';

/// Browsers expose clipboard images only through the `paste` event, handled by
/// web_paste_listener_web.dart, so there is nothing to poll here.
Future<Uint8List?> readClipboardImage() async => null;
