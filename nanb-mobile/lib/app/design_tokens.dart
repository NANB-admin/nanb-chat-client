import 'package:flutter/material.dart';

/// Design tokens for nanb. The dark palette is taken from the Figma redesign
/// ("BDC"); the light one is derived from it, since the design only draws dark.
///
/// Two themes with parallel keys so the same component code reads from a single
/// `DesignTokens` instance.
@immutable
class DesignTokens {
  const DesignTokens({
    required this.bg,
    required this.surface,
    required this.surfaceAlt,
    required this.sunken,
    required this.border,
    required this.borderStrong,
    required this.text,
    required this.textMuted,
    required this.textFaint,
    required this.bubbleIn,
    required this.bubbleInBorder,
    required this.bubbleOut,
    required this.bubbleOutText,
    required this.danger,
    required this.warn,
    required this.accent,
    required this.accentOn,
    required this.accentContainer,
    required this.accentContainerText,
    required this.bubbleOutMuted,
    required this.waveformIdle,
    required this.wallpaperEnd,
    required this.handle,
  });

  final Color bg;
  final Color surface;
  final Color surfaceAlt;
  final Color sunken;
  final Color border;
  final Color borderStrong;
  final Color text;
  final Color textMuted;
  final Color textFaint;
  final Color bubbleIn;
  final Color bubbleInBorder;
  final Color bubbleOut;
  final Color bubbleOutText;
  final Color danger;
  final Color warn;
  final Color accent;
  final Color accentOn;

  /// Selected nav pill, reply quote and view-once mark.
  final Color accentContainer;

  /// Text on [accentContainer].
  final Color accentContainerText;

  /// Time and ticks inside an outgoing bubble.
  final Color bubbleOutMuted;

  /// Unplayed part of a voice waveform.
  final Color waveformIdle;

  /// Bottom of the chat wallpaper gradient; the top is [bg].
  final Color wallpaperEnd;

  /// Sheet drag handle.
  final Color handle;

  static const DesignTokens light = DesignTokens(
    bg: Color(0xFFF6F8FB),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFEDF1F7),
    sunken: Color(0xFFE4EAF2),
    border: Color(0xFFDAE2EC),
    borderStrong: Color(0xFFB4C0CF),
    text: Color(0xFF10151D),
    textMuted: Color(0xFF4A5666),
    textFaint: Color(0xFF6B7889),
    bubbleIn: Color(0xFFFFFFFF),
    bubbleInBorder: Color(0xFFDAE2EC),
    bubbleOut: Color(0xFFD5E5FC),
    bubbleOutText: Color(0xFF10151D),
    danger: Color(0xFFB0322B),
    warn: Color(0xFFA36B12),
    accent: Color(0xFF2C68B8),
    accentOn: Color(0xFFFFFFFF),
    accentContainer: Color(0xFFC2D9FA),
    accentContainerText: Color(0xFF17365F),
    bubbleOutMuted: Color(0xFF3F5C85),
    waveformIdle: Color(0xFFAAB9CC),
    wallpaperEnd: Color(0xFFEAF1FA),
    handle: Color(0xFFA5B1C0),
  );

  static const DesignTokens dark = DesignTokens(
    bg: Color(0xFF10151D),
    surface: Color(0xFF212A35),
    surfaceAlt: Color(0xFF303B48),
    sunken: Color(0xFF0B0F15),
    border: Color(0xFF303B48),
    borderStrong: Color(0xFF647283),
    text: Color(0xFFF2F5F8),
    textMuted: Color(0xFFAAB6C4),
    textFaint: Color(0xFF8E9BAA),
    bubbleIn: Color(0xFF212A35),
    bubbleInBorder: Color(0xFF212A35),
    bubbleOut: Color(0xFF203755),
    bubbleOutText: Color(0xFFF2F5F8),
    danger: Color(0xFFE26B62),
    warn: Color(0xFFD4A04E),
    accent: Color(0xFF95BDF3),
    accentOn: Color(0xFF10151D),
    accentContainer: Color(0xFF284773),
    accentContainerText: Color(0xFFB9D5FA),
    bubbleOutMuted: Color(0xFFB9D5FA),
    waveformIdle: Color(0xFF657C96),
    wallpaperEnd: Color(0xFF14202D),
    handle: Color(0xFF718092),
  );

  /// Convenience: pick the right tokens for a [Brightness].
  static DesignTokens of(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return brightness == Brightness.dark ? dark : light;
  }
}
