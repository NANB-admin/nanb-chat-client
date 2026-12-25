// One active tab per browser. Conditional export: the Web Locks API in the
// browser, always granted elsewhere.
export 'tab_lock_io.dart' if (dart.library.js_interop) 'tab_lock_web.dart';
