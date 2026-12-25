import '../models/sticker_clip.dart';

/// Records a short voice clip from the microphone. Mobile records AAC in an
/// MP4 container with the voice-note recorder; the browser records raw audio
/// and writes it out as WAV.
abstract interface class ClipRecorder {
  /// How long the current recording has run.
  Stream<Duration> get elapsed;

  /// Starts recording. Throws a [StateError] whose message is fit to show the
  /// user when the microphone is unavailable or permission is refused.
  Future<void> start();

  /// Ends the recording and returns it, or null when nothing was recorded.
  Future<StickerClip?> stop();

  /// Throws the recording away.
  Future<void> cancel();

  Future<void> dispose();
}
