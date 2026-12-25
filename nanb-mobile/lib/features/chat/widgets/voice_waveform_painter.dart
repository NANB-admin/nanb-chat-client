import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// A voice note's waveform: 3px bars 3px apart, coloured up to [progress].
class VoiceWaveformPainter extends CustomPainter {
  VoiceWaveformPainter({
    required this.played,
    required this.unplayed,
    required this.progress,
    this.samples,
  });

  final Color played;
  final Color unplayed;
  final double progress;

  /// Per-recording amplitudes (0..255). When null or empty, [_fallbackHeights]
  /// renders a decorative waveform that matches the original design.
  final List<int>? samples;

  static const double _barWidth = 3;
  static const double _gap = 3;

  static const _fallbackHeights = <double>[
    0.30, 0.55, 0.40, 0.75, 0.62, 0.88, 0.50, 0.95, 0.60, 0.78,
    0.42, 0.85, 0.55, 0.90, 0.70, 0.45, 0.82, 0.58, 0.92, 0.40,
    0.65, 0.78, 0.48, 0.85, 0.58, 0.72, 0.40, 0.55,
  ];

  /// Resolved bar heights (0..1) — either normalized sample bytes or the
  /// fallback decorative pattern.
  List<double> get _heights {
    final s = samples;
    if (s == null || s.isEmpty) return _fallbackHeights;
    // Captured silence reads as ~0 — clamp the minimum so every bar is at
    // least visible, otherwise quiet recordings look like an empty bubble.
    const minBar = 0.12;
    return s
        .map((b) => math.max(minBar, (b / 255.0).clamp(0.0, 1.0)))
        .toList(growable: false);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final heights = _heights;
    final barCount = ((size.width + _gap) / (_barWidth + _gap)).floor();
    final progressBarIndex = (progress * barCount).floor();

    for (var i = 0; i < barCount; i++) {
      // Stretch or thin the recording to the bars that fit.
      final h = heights[i * heights.length ~/ barCount] * size.height;
      final x = i * (_barWidth + _gap);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, (size.height - h) / 2, _barWidth, h),
          const Radius.circular(1.5),
        ),
        Paint()..color = i < progressBarIndex ? played : unplayed,
      );
    }
  }

  @override
  bool shouldRepaint(VoiceWaveformPainter oldDelegate) =>
      oldDelegate.played != played ||
      oldDelegate.unplayed != unplayed ||
      oldDelegate.progress != progress ||
      !listEquals(oldDelegate.samples, samples);
}
