// Reads an image off the system clipboard. Conditional export: the native
// clipboard on Android / iOS / desktop, inert in the browser (web pastes
// arrive through web_paste_listener.dart instead).
export 'clipboard_image_reader_io.dart'
    if (dart.library.js_interop) 'clipboard_image_reader_web.dart';
