import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'tab_lock.dart';

/// Web Locks API lock. A tab that has it taken away reloads: that stops its
/// socket, database and crypto at once, and it comes back on the "open in
/// another tab" screen.
TabLock createTabLock() => _WebTabLock();

class _WebTabLock implements TabLock {
  static const _name = 'nanb-chat-active-tab';

  @override
  Future<bool> tryAcquire() => _request(web.LockOptions(ifAvailable: true));

  @override
  Future<void> takeOver() => _request(web.LockOptions(steal: true));

  Future<bool> _request(web.LockOptions options) {
    final granted = Completer<bool>();
    try {
      final held = web.window.navigator.locks.request(
        _name,
        options,
        ((web.Lock? lock) {
          granted.complete(lock != null);
          // The lock is held until this promise settles: never, once granted.
          return lock == null
              ? Future<JSAny?>.value(null).toJS
              : Completer<JSAny?>().future.toJS;
        }).toJS,
      );
      unawaited(held.toDart.then<void>((_) {}, onError: (Object _) {
        if (granted.isCompleted) {
          web.window.location.reload();
        } else {
          granted.complete(true);
        }
      }));
    } catch (_) {
      // No Web Locks here (an insecure context): run as before.
      granted.complete(true);
    }
    return granted.future;
  }
}
