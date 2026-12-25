import 'web_media_stream_base.dart';

/// Only the browser has a media service worker; mobile streams through
/// `LocalMediaStreamServer` instead.
Future<WebMediaStream?> openWebMediaStream({
  required RangeSliceReader read,
  required int totalSize,
  required String mimeType,
}) async =>
    null;
