import 'dart:io';

import '../models/sticker_clip.dart';
import '../voice/voice_recorder_controller.dart';
import 'clip_recorder.dart';
import 'sticker_clip_codec.dart';

/// Phones: the same recorder that makes voice notes, read back into memory.
ClipRecorder createClipRecorder() => _VoiceNoteClipRecorder();

class _VoiceNoteClipRecorder implements ClipRecorder {
  // Keeps recording for a beat after Stop so the last word isn't clipped.
  final VoiceRecorderController _controller = VoiceRecorderController(
    tailGrace: const Duration(milliseconds: 400),
  );

  @override
  Stream<Duration> get elapsed => _controller.elapsed;

  @override
  Future<void> start() => _controller.start();

  @override
  Future<StickerClip?> stop() async {
    final result = await _controller.stop();
    if (result == null) return null;
    final file = File(result.path);
    try {
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) return null;
      final ms = result.duration.inMilliseconds
          .clamp(1, StickerClipCodec.maxDurationMs);
      return StickerClip(bytes: bytes, durationMs: ms);
    } finally {
      try {
        await file.delete();
      } catch (_) {/* best-effort temp cleanup */}
    }
  }

  @override
  Future<void> cancel() => _controller.cancel();

  @override
  Future<void> dispose() => _controller.dispose();
}
