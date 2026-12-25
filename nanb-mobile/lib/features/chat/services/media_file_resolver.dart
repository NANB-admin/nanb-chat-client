import 'dart:io';

import '../models/chat_message.dart';
import 'chunked_media_downloader.dart';
import 'media_cache.dart';
import 'temp_media_store.dart';

/// Resolves a media message to a decrypted FILE on disk — what video players,
/// OS openers and decoders need.
///
/// Ordinary media is already (or becomes) bytes in [MediaCache] and is simply
/// written out. A LARGE (chunked) object is never held in memory: its chunks are
/// fetched, decrypted and verified one at a time straight into the file, so a
/// 500 MB video costs one chunk of RAM. The finished file is kept (tagged for
/// [TempMediaStore] so message deletion, sign-out and boot sweeps still reclaim
/// it) so re-opening a big video doesn't download it again.
class MediaFileResolver {
  MediaFileResolver({
    required MediaCache cache,
    required ChunkedMediaDownloader downloader,
    required TempMediaStore tempStore,
  })  : _cache = cache,
        _downloader = downloader,
        _tempStore = tempStore;

  final MediaCache _cache;
  final ChunkedMediaDownloader _downloader;
  final TempMediaStore _tempStore;

  /// Concurrent requests for the same message share one download.
  final Map<String, Future<String?>> _inflight = {};

  /// Path of the decrypted file for [m], or null when the message has no
  /// loadable media. [label] names the file (kind + extension) so the OS picks
  /// the right viewer. [onProgress] reports chunks completed for large media.
  Future<String?> fileFor(
    ChatMessage m, {
    required String label,
    void Function(int doneChunks, int totalChunks)? onProgress,
  }) {
    final running = _inflight[m.envelopeId];
    if (running != null) return running;
    // Block body on purpose: an arrow would return the removed future itself,
    // and whenComplete would then wait on the future it is attached to.
    final future = _resolve(m, label, onProgress).whenComplete(() {
      _inflight.remove(m.envelopeId);
    });
    _inflight[m.envelopeId] = future;
    return future;
  }

  Future<String?> _resolve(
    ChatMessage m,
    String label,
    void Function(int, int)? onProgress,
  ) async {
    final bytes = await _cache.bytesFor(m);
    if (bytes != null) {
      final path =
          await _tempStore.allocate(envelopeId: m.envelopeId, label: label);
      await File(path).writeAsBytes(bytes, flush: true);
      return path;
    }

    final manifest = _cache.manifestFor(m.envelopeId);
    final key = m.mediaKey;
    if (manifest == null || key == null) return null;

    final path =
        await _tempStore.allocate(envelopeId: m.envelopeId, label: label);
    final done = File(path);
    if (done.existsSync() && done.lengthSync() == manifest.totalSize) {
      return path;
    }
    // Write to a sibling and rename, so an interrupted download never leaves a
    // truncated file that looks complete.
    final partial = File('$path.part');
    final sink = partial.openWrite();
    try {
      await _downloader.download(
        manifest: manifest,
        key: key,
        out: sink,
        onProgress: onProgress,
      );
      await sink.flush();
      await sink.close();
    } catch (_) {
      try {
        await sink.close();
      } catch (_) {/* already failed */}
      try {
        if (partial.existsSync()) await partial.delete();
      } catch (_) {/* best-effort */}
      rethrow;
    }
    await partial.rename(path);
    return path;
  }
}
