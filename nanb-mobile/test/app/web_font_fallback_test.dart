import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/app/web_emoji_font.dart';
import 'package:nanb_chat/app/web_font_fallback.dart';

void main() {
  test('the web build falls back to the bundled Arabic font', () {
    expect(webFontFallback(isWeb: true), contains(arabicFontFamily));
  });

  test('the web build falls back to the bundled emoji font', () {
    expect(webFontFallback(isWeb: true), contains(emojiFontFamily));
  });

  test('phones keep their system fallback fonts', () {
    expect(webFontFallback(isWeb: false), isNull);
  });
}
