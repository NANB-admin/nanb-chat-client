import 'package:flutter/foundation.dart';

import 'web_emoji_font.dart';

/// The bundled font for Arabic script (assets/fonts/NotoNaskhArabic-Regular.ttf).
const String arabicFontFamily = 'NotoNaskhArabic';

/// Fonts to fall back to for scripts the brand fonts don't cover.
///
/// Only the web build needs this: a phone falls back to its system fonts, but
/// the browser build may not fetch Google's fallback fonts (no third-party
/// requests), so Arabic rendered as empty boxes. Null elsewhere, so phones keep
/// their own Arabic font.
List<String>? webFontFallback({bool isWeb = kIsWeb}) =>
    isWeb ? const [arabicFontFamily, emojiFontFamily] : null;
