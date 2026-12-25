import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../app/design_tokens.dart';
import '../conversations_notifier.dart';
import '../models/chat_message.dart';
import '../models/sticker_clip.dart';
import '../services/clip_player.dart';
import '../services/clip_player_factory.dart';
import '../services/sticker_clip_codec.dart';
import 'bubble_stamp.dart';
import 'message_bubble.dart';
import 'sticker_clip_button.dart';

/// A sticker in the thread: just the image on the chat background — no bubble
/// fill, border, caption or size/cipher badge — with the time underneath.
///
/// Lazy-loads the decrypted bytes exactly like `ImageBubbleAsync` (a synchronous
/// cache peek first, so a status-tick rebuild never flashes the placeholder).
///
/// A sticker that carries a voice clip shows a play button over it, and tapping
/// the sticker plays the clip. The clip rides inside the image bytes (see
/// `StickerClipCodec`), so it arrives with the sticker and needs no download of
/// its own.
class StickerBubbleAsync extends StatefulWidget {
  const StickerBubbleAsync({
    super.key,
    required this.message,
    required this.notifier,
    this.createPlayer = createClipPlayer,
    this.status,
  });

  /// Delivery state of my own sticker, ticked beside its time.
  final BubbleStatus? status;

  final ChatMessage message;
  final ConversationsNotifier notifier;

  /// Builds the player for the clip; injectable for tests.
  final ClipPlayer Function() createPlayer;

  @override
  State<StickerBubbleAsync> createState() => _StickerBubbleAsyncState();
}

class _StickerBubbleAsyncState extends State<StickerBubbleAsync> {
  static const _edge = 150.0;

  Uint8List? _bytes;
  StickerClip? _clip;
  ClipPlayer? _player;

  /// Mirrors the player, which is only made when the clip is first played (a
  /// platform audio player per visible sticker would be wasteful).
  final ValueNotifier<bool> _playing = ValueNotifier<bool>(false);

  @override
  void initState() {
    super.initState();
    final cached = widget.notifier.cachedMediaBytes(widget.message);
    if (cached != null) {
      _setBytes(cached);
    } else {
      _load();
    }
  }

  @override
  void didUpdateWidget(StickerBubbleAsync old) {
    super.didUpdateWidget(old);
    if (_bytes == null) _load();
  }

  Future<void> _load() async {
    final bytes = await widget.notifier.mediaBytesFor(widget.message);
    if (!mounted || bytes == null) return;
    setState(() => _setBytes(bytes));
  }

  /// Splits the decrypted bytes into the image to draw and the clip to play.
  void _setBytes(List<int> raw) {
    final parts = StickerClipCodec.unpack(raw);
    final image = parts.image;
    _bytes = image is Uint8List ? image : Uint8List.fromList(image);
    _clip = parts.clip;
  }

  Future<void> _toggleClip() async {
    final clip = _clip;
    if (clip == null) return;
    var player = _player;
    if (player == null) {
      player = _player = widget.createPlayer();
      player.playing.addListener(_mirrorPlaying);
    }
    try {
      if (player.playing.value) {
        await player.stop();
      } else {
        await player.play(clip);
      }
    } catch (_) {
      // A clip that can't play (blocked autoplay, unsupported format) is not
      // worth an error: the sticker itself is still there.
    }
  }

  void _mirrorPlaying() => _playing.value = _player?.playing.value ?? false;

  @override
  void dispose() {
    _player?.playing.removeListener(_mirrorPlaying);
    _player?.dispose();
    _playing.dispose();
    super.dispose();
  }

  String get _time {
    final l = widget.message.serverTs.toLocal();
    final hh = l.hour.toString().padLeft(2, '0');
    final mm = l.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  /// [image] as is, or — for a sticker with a voice clip — tappable, with a
  /// play button in its corner.
  Widget _withClip(Widget image) {
    if (_clip == null) return image;
    return GestureDetector(
      key: const ValueKey('sticker-clip-tap'),
      behavior: HitTestBehavior.opaque,
      onTap: _toggleClip,
      child: Stack(
        fit: StackFit.expand,
        children: [
          image,
          Positioned(
            right: 2,
            bottom: 2,
            child: StickerClipButton(
              key: const ValueKey('sticker-clip-button'),
              playing: _playing,
              onPressed: _toggleClip,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    final mine = widget.message.mine;
    final bytes = _bytes;
    final dpr = MediaQuery.of(context).devicePixelRatio;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: _edge,
              height: _edge,
              child: bytes == null
                  ? DecoratedBox(
                      decoration: BoxDecoration(
                        color: t.surfaceAlt,
                        borderRadius: BorderRadius.circular(16),
                      ),
                    )
                  : _withClip(
                      Image.memory(
                        bytes,
                        fit: BoxFit.contain,
                        cacheWidth: (_edge * dpr).round(),
                        gaplessPlayback: true,
                      ),
                    ),
            ),
            BubbleStamp(time: _time, mine: mine, status: widget.status),
          ],
        ),
      ),
    );
  }
}
