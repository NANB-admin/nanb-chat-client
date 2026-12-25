import 'package:flutter/painting.dart' show TextDirection;

/// Picks a paragraph direction from the first strong directional character,
/// the same rule messaging apps use. Returns null when the text has no strong
/// character yet (empty, digits, emoji), so the caller keeps the ambient
/// direction.
class TextDirectionDetector {
  const TextDirectionDetector._();

  static TextDirection? detect(String text) {
    for (final rune in text.runes) {
      if (_isRtl(rune)) return TextDirection.rtl;
      if (_isLtr(rune)) return TextDirection.ltr;
    }
    return null;
  }

  static bool _isRtl(int r) =>
      (r >= 0x0590 && r <= 0x08FF) || // Hebrew, Arabic, Syriac, Thaana, Arabic Ext
      (r >= 0xFB1D && r <= 0xFDFF) || // presentation forms A
      (r >= 0xFE70 && r <= 0xFEFF); // presentation forms B

  static bool _isLtr(int r) =>
      (r >= 0x41 && r <= 0x5A) ||
      (r >= 0x61 && r <= 0x7A) ||
      (r >= 0xC0 && r <= 0x24F) || // Latin supplements / extended
      (r >= 0x370 && r <= 0x58F); // Greek, Cyrillic, Armenian
}
