import 'dart:async';

import 'package:nanb_chat/features/chat/models/sticker_clip.dart';
import 'package:nanb_chat/features/chat/services/clip_recorder.dart';

/// A [ClipRecorder] that records nothing: it hands back [clip] on stop, or
/// refuses to start with [startError].
class FakeClipRecorder implements ClipRecorder {
  FakeClipRecorder({this.clip, this.startError});

  final StickerClip? clip;
  final StateError? startError;
  final StreamController<Duration> _elapsed =
      StreamController<Duration>.broadcast();
  bool started = false;
  bool cancelled = false;
  bool disposed = false;

  /// Reports that [elapsed] of recording has passed.
  void tick(Duration elapsed) => _elapsed.add(elapsed);

  @override
  Stream<Duration> get elapsed => _elapsed.stream;

  @override
  Future<void> start() async {
    if (startError != null) throw startError!;
    started = true;
  }

  @override
  Future<StickerClip?> stop() async => clip;

  @override
  Future<void> cancel() async => cancelled = true;

  @override
  Future<void> dispose() async {
    disposed = true;
    await _elapsed.close();
  }
}
