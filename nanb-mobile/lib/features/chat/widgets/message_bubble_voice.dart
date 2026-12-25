import 'package:flutter/material.dart';

import '../../../app/design_tokens.dart';
import '../../../app/widgets/app_icon.dart';
import '../voice/voice_player_controller.dart';
import 'bubble_stamp.dart';
import 'bubble_style.dart';
import 'message_bubble.dart';
import 'voice_waveform_painter.dart';

/// Voice-note bubble. When `controller` is supplied, the play icon, waveform
/// progress, and duration label rebind to the controller's state on each
/// `notifyListeners`. Tapping the play icon invokes [onPlayPause].
///
/// `controller`-less rendering uses the static `duration` + `progress` props
/// — useful for preview / design-mode rendering.
class MessageBubbleVoice extends StatelessWidget {
  const MessageBubbleVoice({
    super.key,
    required this.time,
    required this.mine,
    this.controller,
    this.duration = '0:00',
    this.progress = 0.0,
    this.onPlayPause,
    this.onSeek,
    this.waveformSamples,
    this.status,
  });

  /// Delivery state of my own note, ticked beside its time.
  final BubbleStatus? status;

  final String time;
  final bool mine;
  final VoicePlayerController? controller;

  /// Duration label used when `controller` is null (not yet loaded) —
  /// callers pass the descriptor's recorded duration so the real length
  /// shows before the audio is ever downloaded.
  final String duration;

  /// Fallback used when `controller` is null. 0..1.
  final double progress;

  final VoidCallback? onPlayPause;

  /// Called with the tapped/dragged fraction (0..1) of the waveform —
  /// WhatsApp-style scrubbing. Null disables seeking (e.g. not loaded yet).
  final ValueChanged<double>? onSeek;

  /// Per-recording amplitude bars (each 0..255). Null falls back to the
  /// static decorative waveform — used when the message predates the
  /// waveform feature or the sender's recording was too short to capture
  /// amplitudes.
  final List<int>? waveformSamples;

  @override
  Widget build(BuildContext context) {
    if (controller == null) return _build(context, progress, duration, false);
    return AnimatedBuilder(
      animation: controller!,
      builder: (ctx, _) => _build(
        ctx,
        controller!.progress,
        controller!.durationLabel,
        controller!.isPlaying,
      ),
    );
  }

  Widget _build(BuildContext context, double prog, String durLabel, bool playing) {
    final t = DesignTokens.of(context);
    final bg = mine ? t.bubbleOut : t.bubbleIn;
    final muted = mine ? t.bubbleOutMuted : t.textMuted;
    final maxWidth = BubbleStyle.maxWidth(context);
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        padding: BubbleStyle.padding,
        width: maxWidth < 240 ? maxWidth : 240,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BubbleStyle.radius(mine: mine),
          border: Border.all(color: mine ? Colors.transparent : t.bubbleInBorder),
        ),
        child: Row(
          children: [
            GestureDetector(
              onTap: onPlayPause,
              child: Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: t.accent,
                  shape: BoxShape.circle,
                ),
                child: playing
                    ? Icon(Icons.pause, color: t.accentOn, size: 18)
                    : AppIcon('play', color: t.accentOn, size: 16),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: 24,
                    child: LayoutBuilder(
                      builder: (ctx, constraints) {
                        final w = constraints.maxWidth;
                        void seekAt(double dx) {
                          if (onSeek == null || w <= 0) return;
                          onSeek!((dx / w).clamp(0.0, 1.0));
                        }

                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapDown: (d) => seekAt(d.localPosition.dx),
                          onHorizontalDragStart: (d) =>
                              seekAt(d.localPosition.dx),
                          onHorizontalDragUpdate: (d) =>
                              seekAt(d.localPosition.dx),
                          child: CustomPaint(
                            size: Size(w, 24),
                            painter: VoiceWaveformPainter(
                              played: t.accent,
                              unplayed: t.waveformIdle,
                              progress: prog.clamp(0.0, 1.0),
                              samples: waveformSamples,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        durLabel,
                        style: TextStyle(
                          fontSize: 11,
                          height: 14 / 11,
                          color: muted,
                        ),
                      ),
                      BubbleStamp(time: time, mine: mine, status: status),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
