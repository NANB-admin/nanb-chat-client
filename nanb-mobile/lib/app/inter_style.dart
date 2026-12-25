import 'package:flutter/material.dart';

import 'web_font_fallback.dart';

/// `Inter` style for names, titles, labels and times. Monospace (`monoStyle`)
/// is reserved for codes, recovery phrases and ids.
TextStyle interStyle({
  required double fontSize,
  Color? color,
  double? letterSpacing,
  FontWeight? fontWeight,
}) {
  return TextStyle(
    fontFamily: 'Inter',
    fontFamilyFallback: webFontFallback(),
    fontSize: fontSize,
    color: color,
    letterSpacing: letterSpacing,
    fontWeight: fontWeight,
  );
}
