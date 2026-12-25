import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

import '../../../core/platform/browser_object_url.dart';
import '../models/sticker_clip.dart';
import 'clip_player.dart';

/// Browser: a plain audio element over a `blob:` URL. (The web client has no
/// voice-note playback; an audio element is all a clip needs.)
ClipPlayer createClipPlayer() => _WebClipPlayer();

class _WebClipPlayer implements ClipPlayer {
  final ValueNotifier<bool> _playing = ValueNotifier<bool>(false);
  web.HTMLAudioElement? _audio;
  String? _url;

  @override
  ValueListenable<bool> get playing => _playing;

  @override
  Future<void> play(StickerClip clip) async {
    await stop();
    final url = createObjectUrl(clip.bytes, clip.mimeType);
    if (url == null) throw StateError("Couldn't play that clip.");
    final audio = web.HTMLAudioElement()..src = url;
    audio.onended = ((web.Event _) {
      if (_audio == audio) _playing.value = false;
    }).toJS;
    _audio = audio;
    _url = url;
    _playing.value = true;
    try {
      await audio.play().toDart;
    } catch (e) {
      // Autoplay blocked or the format isn't playable here.
      _playing.value = false;
      web.console.warn('sticker clip could not play: $e'.toJS);
      rethrow;
    }
  }

  @override
  Future<void> stop() async {
    _playing.value = false;
    final audio = _audio;
    _audio = null;
    if (audio != null) {
      audio.onended = null;
      audio.pause();
    }
    final url = _url;
    _url = null;
    if (url != null) revokeObjectUrl(url);
  }

  @override
  Future<void> dispose() async {
    await stop();
    _playing.dispose();
  }
}
