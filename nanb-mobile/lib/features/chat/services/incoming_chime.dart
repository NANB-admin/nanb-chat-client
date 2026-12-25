import 'chime_player_stub.dart'
    if (dart.library.js_interop) 'chime_player_web.dart';

/// A short sound for an inbound message. The browser build has no OS
/// notification sound the way a phone does, so it plays one itself.
abstract class IncomingChime {
  void play();
}

/// The bundled chime (a soft two-note ding, assets/sounds/chime.wav).
///
/// It is a real file served from the site's own origin rather than a `data:`
/// URL: the web page's Content-Security-Policy only allows audio from `'self'`,
/// blob: and the media CDN, so a `data:` source was silently blocked.
const String chimeAsset = 'assets/sounds/chime.wav';

/// Plays [chimeAsset]. Best-effort — a blocked autoplay or any failure just
/// means no sound — and rate-limited so a burst of messages is one chime, not a
/// stutter.
class AudioIncomingChime implements IncomingChime {
  AudioIncomingChime({
    Future<void> Function(String assetPath)? playAsset,
    DateTime Function()? now,
    this.minGap = const Duration(milliseconds: 1500),
  })  : _playAsset = playAsset ?? playChimeAsset,
        _now = now ?? DateTime.now;

  final Future<void> Function(String assetPath) _playAsset;
  final DateTime Function() _now;
  final Duration minGap;
  DateTime? _last;

  @override
  void play() {
    final t = _now();
    final last = _last;
    if (last != null && t.difference(last) < minGap) return;
    _last = t;
    _playAsset(chimeAsset).catchError((Object _) {});
  }
}
