import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Calls [onImage] for every image file on a page-level `paste` event and
/// swallows that event so no stray text is inserted. Returns a disposer.
void Function() listenForPastedImages(
  void Function(Uint8List bytes, String mime) onImage,
) {
  void handler(web.ClipboardEvent event) {
    final files = event.clipboardData?.files;
    if (files == null) return;
    final images = <web.File>[];
    for (var i = 0; i < files.length; i++) {
      final f = files.item(i);
      if (f != null && f.type.startsWith('image/')) images.add(f);
    }
    if (images.isEmpty) return;
    event.preventDefault();
    for (final f in images) {
      f.arrayBuffer().toDart.then((buf) {
        onImage(buf.toDart.asUint8List(), f.type);
      });
    }
  }

  final js = handler.toJS;
  web.document.addEventListener('paste', js);
  return () => web.document.removeEventListener('paste', js);
}
