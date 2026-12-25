import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The bundled colour-emoji font (assets/fonts/NotoColorEmoji.ttf).
const String emojiFontFamily = 'NotoColorEmoji';

/// Loads the colour-emoji font into the web build in the background.
///
/// The browser build may not fetch Google's fallback fonts (zero third-party
/// requests), so without this every emoji rendered as an empty box. It must be
/// the vector (COLRv1) build: the bitmap one crashed the web renderer. The font
/// is 5 MB, so it is loaded after startup rather than declared in the font
/// manifest (which would block first paint); text re-lays out once it lands.
/// A no-op off web (phones use the system emoji font) and best-effort: failing
/// to load only leaves emoji as boxes.
Future<void> loadWebEmojiFont({bool isWeb = kIsWeb}) async {
  if (!isWeb) return;
  try {
    final loader = FontLoader(emojiFontFamily)
      ..addFont(rootBundle.load('assets/fonts/NotoColorEmoji.ttf'));
    await loader.load();
  } catch (_) {/* emoji stay as boxes; everything else works */}
}
