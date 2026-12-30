import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

/// Play/pause, a draggable seek bar and "elapsed / total" for a playing video.
class VideoControlsBar extends StatefulWidget {
  const VideoControlsBar({super.key, required this.controller});

  final VideoPlayerController controller;

  @override
  State<VideoControlsBar> createState() => _VideoControlsBarState();
}

class _VideoControlsBarState extends State<VideoControlsBar> {
  /// Slider value (ms) while the finger is down; null otherwise so the bar
  /// follows playback instead of fighting the drag.
  double? _dragMs;
  bool _wasPlayingBeforeDrag = false;

  static String format(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '${d.inMinutes}:$s';
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: c,
      builder: (context, value, _) {
        final totalMs = value.duration.inMilliseconds.toDouble();
        final posMs = (_dragMs ?? value.position.inMilliseconds.toDouble())
            .clamp(0.0, totalMs > 0 ? totalMs : 1.0);
        return Container(
          color: Colors.black54,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: SafeArea(
            top: false,
            child: Row(
              children: [
                IconButton(
                  color: Colors.white,
                  icon: Icon(value.isPlaying ? Icons.pause : Icons.play_arrow),
                  onPressed: () {
                    if (value.isPlaying) {
                      c.pause();
                    } else if (value.position >= value.duration) {
                      c.seekTo(Duration.zero).then((_) => c.play());
                    } else {
                      c.play();
                    }
                  },
                ),
                Text(
                  format(Duration(milliseconds: posMs.round())),
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
                Expanded(
                  child: Slider(
                    min: 0,
                    max: totalMs > 0 ? totalMs : 1.0,
                    value: posMs,
                    // Seeking on every movement makes the decoder thrash, and
                    // on a streamed video starts a download per position: only
                    // the thumb moves until the finger lifts.
                    onChangeStart: (v) {
                      _wasPlayingBeforeDrag = value.isPlaying;
                      c.pause();
                      setState(() => _dragMs = v);
                    },
                    onChanged: (v) => setState(() => _dragMs = v),
                    onChangeEnd: (v) async {
                      await c.seekTo(Duration(milliseconds: v.round()));
                      if (mounted) setState(() => _dragMs = null);
                      if (_wasPlayingBeforeDrag) await c.play();
                    },
                  ),
                ),
                Text(
                  format(value.duration),
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
