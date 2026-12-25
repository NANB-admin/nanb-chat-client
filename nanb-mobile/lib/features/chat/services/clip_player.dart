import 'package:flutter/foundation.dart';

import '../models/sticker_clip.dart';

/// Plays a sticker's voice clip. One instance plays one clip at a time:
/// starting another replaces it. Mobile plays through the audio plugin, the
/// browser through an audio element.
abstract interface class ClipPlayer {
  /// True from the moment [play] starts until the clip ends or is stopped.
  ValueListenable<bool> get playing;

  /// Starts [clip] from the beginning, stopping any clip already playing.
  Future<void> play(StickerClip clip);

  Future<void> stop();

  Future<void> dispose();
}
