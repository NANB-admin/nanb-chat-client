# Vendored: video_thumbnail 0.5.6

Copy of the pub.dev package (MIT, see `LICENSE`), wired in through
`dependency_overrides` in `../../pubspec.yaml`.

Only change: `android/build.gradle` no longer declares its own `buildscript` /
`repositories` blocks. They used `jcenter()`, which Gradle 9 (required by
Flutter 3.50) removed. 0.5.6 was the newest release at the time.

Delete this directory and the override once upstream ships a fix, or once the
app moves to another thumbnail plugin.
