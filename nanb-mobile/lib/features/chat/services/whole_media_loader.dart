import 'dart:typed_data';

import '../models/chat_message.dart';
import '../models/chunked_media_limits.dart';
import 'chunked_media_downloader.dart';
import 'media_cache.dart';

/// All the bytes of a message's media, whether it was sent as one blob or in
/// pieces — for saving and forwarding, which need the whole file.
class WholeMediaLoader {
  WholeMediaLoader({
    required MediaCache cache,
    required ChunkedMediaDownloader downloader,
  })  : _cache = cache,
        _downloader = downloader;

  final MediaCache _cache;
  final ChunkedMediaDownloader _downloader;

  /// Null when there is no media, or it is too big to hold in memory.
  Future<List<int>?> load(ChatMessage m) async {
    final bytes = await _cache.bytesFor(m);
    if (bytes != null) return bytes;
    final manifest = _cache.manifestFor(m.envelopeId);
    final key = m.mediaKey;
    if (manifest == null ||
        key == null ||
        manifest.totalSize > ChunkedMediaLimits.maxSingleBlobBytes) {
      return null;
    }
    final out = BytesBuilder(copy: false);
    for (var i = 0; i < manifest.chunks.length; i++) {
      out.add(await _downloader.fetchChunk(
          manifest: manifest, key: key, index: i));
    }
    return out.takeBytes();
  }
}
