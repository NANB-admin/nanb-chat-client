import 'package:video_player/video_player.dart';

/// A player that records seeks without touching any platform plugin: it is
/// never initialised.
class FakeVideoController extends VideoPlayerController {
  FakeVideoController({bool playing = false, bool buffering = false})
      : super.networkUrl(Uri.parse('https://example.invalid/video.mp4')) {
    value = VideoPlayerValue(
      duration: const Duration(minutes: 1),
      position: const Duration(seconds: 30),
      isPlaying: playing,
      isBuffering: buffering,
    );
  }

  final List<Duration> seeks = [];

  @override
  Future<void> seekTo(Duration position) async => seeks.add(position);

  @override
  Future<void> play() async => value = value.copyWith(isPlaying: true);

  @override
  Future<void> pause() async => value = value.copyWith(isPlaying: false);
}
