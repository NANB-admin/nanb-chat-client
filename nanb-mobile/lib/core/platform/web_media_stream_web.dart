import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:math';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'web_media_stream_base.dart';

/// Streams registered with the media service worker, by id.
final Map<String, _Stream> _streams = {};
bool _listening = false;

/// Registers `media_stream_sw.js` and exposes a stream at a same-origin URL.
/// Null when service workers aren't usable (the caller falls back to building
/// the whole file first).
Future<WebMediaStream?> openWebMediaStream({
  required RangeSliceReader read,
  required int totalSize,
  required String mimeType,
}) async {
  try {
    final sw = web.window.navigator.serviceWorker;
    await sw.register('media_stream_sw.js'.toJS).toDart;
    await sw.ready.toDart;
    if (sw.controller == null) {
      // The worker claims open pages when it activates; wait for that.
      final claimed = Completer<void>();
      sw.addEventListener(
        'controllerchange',
        ((web.Event _) {
          if (!claimed.isCompleted) claimed.complete();
        }).toJS,
      );
      await claimed.future.timeout(const Duration(seconds: 4));
    }
    if (sw.controller == null) return null;
    _listen(sw);
    final id = _newId();
    final stream = _Stream(id, read, totalSize, mimeType);
    _streams[id] = stream;
    return stream;
  } catch (_) {
    return null;
  }
}

void _listen(web.ServiceWorkerContainer sw) {
  if (_listening) return;
  _listening = true;
  sw.addEventListener(
    'message',
    ((web.MessageEvent e) {
      final data = e.data;
      if (data == null || !data.isA<JSObject>()) return;
      final msg = data as JSObject;
      if (msg.getProperty<JSString?>('type'.toJS)?.toDart != 'nanb-stream-range') {
        return;
      }
      final id = msg.getProperty<JSString?>('id'.toJS)?.toDart;
      final range = msg.getProperty<JSString?>('range'.toJS)?.toDart;
      final stream = id == null ? null : _streams[id];
      if (stream == null || e.ports.length == 0) return;
      unawaited(stream.answer(range, e.ports.toDart.first));
    }).toJS,
  );
}

String _newId() {
  final r = Random.secure();
  return List.generate(
    12,
    (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

class _Stream implements WebMediaStream {
  _Stream(this.id, this._read, this._total, this._mime);

  final String id;
  final RangeSliceReader _read;
  final int _total;
  final String _mime;

  @override
  String get url => '/__stream/$id/video.mp4';

  Future<void> answer(String? range, web.MessagePort port) async {
    final reply = JSObject();
    try {
      final slice = await _read(range);
      if (slice == null) {
        reply
          ..setProperty('unsatisfiable'.toJS, true.toJS)
          ..setProperty('total'.toJS, _total.toJS);
      } else {
        reply
          ..setProperty('start'.toJS, slice.start.toJS)
          ..setProperty('end'.toJS, slice.end.toJS)
          ..setProperty('total'.toJS, slice.total.toJS)
          ..setProperty('mime'.toJS, _mime.toJS)
          ..setProperty(
            'data'.toJS,
            Uint8List.fromList(slice.bytes).buffer.toJS,
          );
      }
    } catch (_) {
      reply.setProperty('error'.toJS, true.toJS);
    }
    port.postMessage(reply);
  }

  @override
  Future<void> close() async {
    _streams.remove(id);
  }
}
