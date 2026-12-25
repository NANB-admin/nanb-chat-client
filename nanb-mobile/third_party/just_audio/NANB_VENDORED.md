# just_audio 0.9.46, vendored with one change

Upstream: https://pub.dev/packages/just_audio/versions/0.9.46 (unchanged except below).

Change: `android/src/main/java/com/ryanheise/just_audio/AudioPlayer.java` sets
`AUDIO_OFFLOAD_MODE_DISABLED` instead of `AUDIO_OFFLOAD_MODE_ENABLED`.

Why: on the Pixel 10 the first play of a voice note after the app starts is silent.
The AAC compress-offload stream stays muted (gain -inf) and consumes no frames; the
second play works. just_audio offers no option to turn offload off.

To drop this: remove the `just_audio` entry under `dependency_overrides` in
`pubspec.yaml` and delete this folder, once upstream allows disabling offload.
