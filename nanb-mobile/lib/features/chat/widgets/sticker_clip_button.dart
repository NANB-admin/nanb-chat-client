import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// The round play / stop button shown over a sticker that carries a voice
/// clip.
class StickerClipButton extends StatelessWidget {
  const StickerClipButton({
    super.key,
    required this.playing,
    required this.onPressed,
    this.size = 30,
  });

  /// True while the clip plays, which turns the button into a stop button.
  final ValueListenable<bool> playing;
  final VoidCallback onPressed;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: playing,
      builder: (context, isPlaying, _) => Semantics(
        button: true,
        label: isPlaying ? 'Stop voice clip' : 'Play voice clip',
        child: Material(
          color: Colors.black54,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onPressed,
            child: SizedBox(
              width: size,
              height: size,
              child: Icon(
                isPlaying ? Icons.stop_rounded : Icons.play_arrow_rounded,
                color: Colors.white,
                size: size * 0.66,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
