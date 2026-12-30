import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import 'video_controls_bar.dart';

/// The video and everything drawn over it: tap to show or hide the controls,
/// double-tap a side to skip, a spinner while buffering, and controls that get
/// out of the way during playback.
class VideoStage extends StatefulWidget {
  const VideoStage({
    super.key,
    required this.controller,
    required this.topBar,
  });

  final VideoPlayerController controller;
  final Widget topBar;

  static const Duration skip = Duration(seconds: 10);
  static const Duration hideAfter = Duration(seconds: 3);

  @override
  State<VideoStage> createState() => _VideoStageState();
}

class _VideoStageState extends State<VideoStage> {
  bool _controlsVisible = true;
  double _tapX = 0;
  Timer? _hideTimer;

  VideoPlayerController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _c.addListener(_showWhenFinished);
    _scheduleHide();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _c.removeListener(_showWhenFinished);
    super.dispose();
  }

  void _showWhenFinished() {
    if (!_controlsVisible && _c.value.isCompleted) {
      setState(() => _controlsVisible = true);
    }
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(VideoStage.hideAfter, () {
      if (mounted && _c.value.isPlaying) {
        setState(() => _controlsVisible = false);
      }
    });
  }

  void _toggleControls() {
    setState(() => _controlsVisible = !_controlsVisible);
    _scheduleHide();
  }

  void _skipTowards(double x, double width) {
    final step = x < width / 2 ? -VideoStage.skip : VideoStage.skip;
    final target = _c.value.position + step;
    final end = _c.value.duration;
    _c.seekTo(target < Duration.zero
        ? Duration.zero
        : (target > end ? end : target));
  }

  Future<void> _togglePlay() async {
    final value = _c.value;
    if (value.isPlaying) {
      await _c.pause();
    } else {
      if (value.position >= value.duration) await _c.seekTo(Duration.zero);
      await _c.play();
    }
    _scheduleHide();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) => Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(
            key: const ValueKey('video-surface'),
            behavior: HitTestBehavior.opaque,
            onTap: _toggleControls,
            onDoubleTapDown: (d) => _tapX = d.localPosition.dx,
            onDoubleTap: () => _skipTowards(_tapX, box.maxWidth),
            child: Center(
              child: ValueListenableBuilder<VideoPlayerValue>(
                valueListenable: _c,
                builder: (_, value, _) => AspectRatio(
                  aspectRatio: value.aspectRatio,
                  child: VideoPlayer(_c),
                ),
              ),
            ),
          ),
          Center(
            child: ValueListenableBuilder<VideoPlayerValue>(
              valueListenable: _c,
              builder: (_, value, _) {
                if (value.isBuffering) {
                  return const CircularProgressIndicator(color: Colors.white);
                }
                if (!_controlsVisible) return const SizedBox.shrink();
                return IconButton.filled(
                  tooltip: value.isPlaying ? 'Pause video' : 'Play video',
                  style: IconButton.styleFrom(backgroundColor: Colors.black54),
                  iconSize: 44,
                  color: Colors.white,
                  icon: Icon(value.isPlaying ? Icons.pause : Icons.play_arrow),
                  onPressed: _togglePlay,
                );
              },
            ),
          ),
          if (_controlsVisible) ...[
            Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                height: MediaQuery.paddingOf(context).top + kToolbarHeight,
                child: widget.topBar,
              ),
            ),
            // A column, so the bar takes only its own height: given the whole
            // stage its slider would fill it and swallow every tap.
            Column(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [VideoControlsBar(controller: _c)],
            ),
          ],
        ],
      ),
    );
  }
}
