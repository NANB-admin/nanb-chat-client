import '../../features/chat/services/media_chunk_source.dart';

/// A file the user chose in the browser. It is read straight from the browser's
/// `File` (one slice at a time), never through its `blob:` URL — the site's
/// Content-Security-Policy deliberately does not let scripts fetch `blob:` URLs.
abstract interface class PickedBrowserFile implements MediaChunkSource {
  String get name;

  /// The browser's detected media type; empty when it couldn't tell.
  String get mimeType;
}
