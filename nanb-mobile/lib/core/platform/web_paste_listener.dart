// Listens for images pasted into the browser page (Ctrl/Cmd+V, context-menu
// Paste). Conditional export: a real listener in the browser, inert elsewhere.
export 'web_paste_listener_io.dart'
    if (dart.library.js_interop) 'web_paste_listener_web.dart';
