import 'package:flutter/foundation.dart';
import 'package:nanb_chat/features/chat/models/sticker_clip.dart';
import 'package:nanb_chat/features/chat/services/clip_player.dart';

/// A [ClipPlayer] that makes no sound: it records what it was asked to play.
class FakeClipPlayer implements ClipPlayer {
  final ValueNotifier<bool> _playing = ValueNotifier<bool>(false);
  final List<StickerClip> played = [];
  int stopCount = 0;
  bool disposed = false;

  @override
  ValueListenable<bool> get playing => _playing;

  @override
  Future<void> play(StickerClip clip) async {
    played.add(clip);
    _playing.value = true;
  }

  /// The clip reached its end.
  void finish() => _playing.value = false;

  @override
  Future<void> stop() async {
    stopCount++;
    _playing.value = false;
  }

  @override
  Future<void> dispose() async => disposed = true;
}
