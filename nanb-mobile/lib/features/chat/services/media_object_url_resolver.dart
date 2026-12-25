import '../../../core/platform/browser_blob_builder.dart';
import '../models/chat_message.dart';
import 'blob_builder_sink.dart';
import 'chunked_media_downloader.dart';
import 'media_cache.dart';

/// The browser counterpart of `MediaFileResolver`: turns a LARGE (chunked) media
/// message into a playable `blob:` URL. A browser has no file system, so the
/// chunks are downloaded one at a time, each handed to the browser as its own
/// Blob, and joined by reference at the end — the Dart heap only ever holds the
/// chunk in flight. The finished URL is kept so re-opening a video doesn't
/// download it again.
class MediaObjectUrlResolver {
  MediaObjectUrlResolver({
    required MediaCache cache,
    required ChunkedMediaDownloader downloader,
    BrowserBlobBuilder Function()? builderFactory,
  })  : _cache = cache,
        _downloader = downloader,
        _builderFactory = builderFactory ?? createBrowserBlobBuilder;

  final MediaCache _cache;
  final ChunkedMediaDownloader _downloader;
  final BrowserBlobBuilder Function() _builderFactory;

  final Map<String, String> _urls = {};
  final Map<String, Future<String?>> _inflight = {};

  /// A `blob:` URL for the chunked media of [m], or null when [m] isn't a known
  /// chunked object (call `MediaCache.bytesFor` first so its manifest is found)
  /// or the browser refused the Blob. [onProgress] reports chunks completed.
  Future<String?> urlFor(
    ChatMessage m, {
    required String mimeType,
    void Function(int doneChunks, int totalChunks)? onProgress,
  }) {
    final done = _urls[m.envelopeId];
    if (done != null) return Future.value(done);
    final running = _inflight[m.envelopeId];
    if (running != null) return running;
    // Block body on purpose (see MediaFileResolver.fileFor).
    final future = _build(m, mimeType, onProgress).whenComplete(() {
      _inflight.remove(m.envelopeId);
    });
    _inflight[m.envelopeId] = future;
    return future;
  }

  Future<String?> _build(
    ChatMessage m,
    String mimeType,
    void Function(int, int)? onProgress,
  ) async {
    final manifest = _cache.manifestFor(m.envelopeId);
    final key = m.mediaKey;
    if (manifest == null || key == null) return null;
    final builder = _builderFactory();
    await _downloader.download(
      manifest: manifest,
      key: key,
      out: BlobBuilderSink(builder),
      onProgress: onProgress,
    );
    final url = builder.finish(mimeType);
    if (url != null) _urls[m.envelopeId] = url;
    return url;
  }
}
