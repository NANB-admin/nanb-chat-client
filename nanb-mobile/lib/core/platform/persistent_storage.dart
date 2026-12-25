// Asks the browser to treat this origin's storage (session, keys, chat
// database) as persistent so it is not evicted. Conditional export: a real
// request in the browser, inert elsewhere.
export 'persistent_storage_io.dart'
    if (dart.library.js_interop) 'persistent_storage_web.dart';
