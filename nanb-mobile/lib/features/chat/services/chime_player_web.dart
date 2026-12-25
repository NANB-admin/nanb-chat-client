import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:web/web.dart' as web;

/// Plays the bundled chime with a plain browser audio element.
///
/// This replaced `just_audio` for the chime: that layer swallowed every failure,
/// so a blocked or failed play was indistinguishable from "no sound". A blocked
/// autoplay is logged to the browser console instead of vanishing.
Future<void> playChimeAsset(String assetPath) async {
  final audio = web.HTMLAudioElement()
    ..src = ui_web.assetManager.getAssetUrl(assetPath)
    ..volume = 0.7;
  try {
    await audio.play().toDart;
  } catch (e) {
    web.console.warn('chime could not play: $e'.toJS);
  }
}
