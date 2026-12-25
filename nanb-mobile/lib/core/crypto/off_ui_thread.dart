import 'dart:isolate';

import 'package:flutter/foundation.dart' show kIsWeb;

/// Runs [task] off the UI isolate on a phone, and inline in the browser.
///
/// Heavy crypto (AES-GCM / SHA-256 over multi-MB media) is pushed to a
/// background isolate so the UI doesn't jank. A browser has no isolates:
/// `Isolate.run` throws `Unsupported operation: new RawReceivePort` there, which
/// silently broke every media send AND every media download on the web client
/// (stickers stayed an empty box; sending failed with "Couldn't send").
Future<T> runOffUiThread<T>(Future<T> Function() task, {bool isWeb = kIsWeb}) =>
    isWeb ? task() : Isolate.run(task);
