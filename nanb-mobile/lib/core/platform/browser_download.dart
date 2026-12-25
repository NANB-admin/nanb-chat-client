// Hands decrypted bytes to the user as a browser file download.
// Conditional export: real implementation in the browser, inert elsewhere.
export 'browser_download_io.dart'
    if (dart.library.js_interop) 'browser_download_web.dart';
