import 'dart:async';
import 'dart:io';
import 'dart:math';

import '../models/chunk_manifest.dart';
import 'chunk_range_reader.dart';

/// Serves one large (chunked) media object to the platform video player over
/// loopback HTTP with `Range` support, decrypting chunks only as they are asked
/// for. The player starts after the first chunk instead of after the last, and
/// seeking fetches just the chunks it lands in.
///
/// Bound to 127.0.0.1 on an ephemeral port behind an unguessable path token, so
/// nothing off the device (and no other app that doesn't know the token) can
/// read the plaintext. Every chunk is verified by `fetchChunk` before it is
/// served.
///
/// Android's player gives up on a read that is silent for 8 seconds, and its
/// retry can resume at the wrong offset. A chunk that is slower than that must
/// therefore never leave the connection quiet: before the response starts the
/// player is redirected back here (which restarts its timer), and mid-response
/// the tail of the current chunk is trickled out until the next one arrives.
class LocalMediaStreamServer {
  LocalMediaStreamServer({
    required ChunkManifest manifest,
    required Future<List<int>> Function(int index) fetchChunk,
    this.mimeType = 'video/mp4',
    int cachedChunks = 3,
    this.redirectAfter = const Duration(seconds: 5),
    this.dripEvery = const Duration(seconds: 4),
    this.holdBackBytes = 64 * 1024,
    this.dripBytes = 1024,
  }) : _reader = ChunkRangeReader(
          manifest: manifest,
          fetchChunk: fetchChunk,
          cachedChunks: cachedChunks,
        );

  final ChunkRangeReader _reader;
  final String mimeType;
  final Duration redirectAfter;
  final Duration dripEvery;
  final int holdBackBytes;
  final int dripBytes;

  HttpServer? _server;
  late final String _token = _newToken();

  Future<Uri> start() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server = server;
    server.listen(_handle, onError: (Object _) {});
    return Uri(
      scheme: 'http',
      host: InternetAddress.loopbackIPv4.address,
      port: server.port,
      path: '/$_token/video.mp4',
    );
  }

  Future<void> close() async {
    final s = _server;
    _server = null;
    _reader.clear();
    await s?.close(force: true);
  }

  static String _newToken() {
    final r = Random.secure();
    return List.generate(
      16,
      (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  Future<void> _handle(HttpRequest req) async {
    final res = req.response;
    try {
      if (req.uri.pathSegments.isEmpty || req.uri.pathSegments.first != _token) {
        res.statusCode = HttpStatus.notFound;
        return;
      }
      final total = _reader.totalSize;
      res.headers
        ..set(HttpHeaders.acceptRangesHeader, 'bytes')
        ..set(HttpHeaders.contentTypeHeader, mimeType);
      final header = req.headers.value(HttpHeaders.rangeHeader);
      final range =
          header == null ? null : ChunkRangeReader.parseRange(header, total);
      if (header != null && range == null) {
        res.statusCode = HttpStatus.requestedRangeNotSatisfiable;
        res.headers.set(HttpHeaders.contentRangeHeader, 'bytes */$total');
        return;
      }
      final start = range?.$1 ?? 0;
      final end = range?.$2 ?? total - 1;
      if (req.method != 'HEAD' &&
          !await _readyWithin(
            _reader.chunk(_reader.chunkAt(start)),
            redirectAfter,
          )) {
        res.statusCode = HttpStatus.temporaryRedirect;
        res.headers.set(HttpHeaders.locationHeader, req.requestedUri.toString());
        res.contentLength = 0;
        return;
      }
      res.statusCode = range == null ? HttpStatus.ok : HttpStatus.partialContent;
      if (range != null) {
        res.headers.set(HttpHeaders.contentRangeHeader, 'bytes $start-$end/$total');
      }
      res.contentLength = end - start + 1;
      if (req.method == 'HEAD') return;

      // Buffered output would sit on the trickled bytes instead of sending them.
      res.bufferOutput = false;
      await _writeBody(res, start, end);
    } catch (_) {
      // A failed chunk or a dropped client: cut the connection so the player
      // sees an error rather than a silently short body.
      try {
        (await res.detachSocket()).destroy();
      } catch (_) {/* already closed */}
      return;
    } finally {
      try {
        await res.close();
      } catch (_) {/* client went away */}
    }
  }

  Future<void> _writeBody(HttpResponse res, int start, int end) async {
    var pos = start;
    for (var i = _reader.chunkAt(start); pos <= end; i++) {
      final chunk = await _reader.chunk(i);
      _reader.prefetch(i + 1);
      final base = _reader.chunkStart(i);
      final from = pos - base;
      final to = min(end - base + 1, chunk.length);
      final piece =
          from == 0 && to == chunk.length ? chunk : chunk.sublist(from, to);
      pos = base + to;
      if (pos > end) {
        res.add(piece);
      } else {
        await _writeWhileLoading(res, piece, _reader.chunk(i + 1));
      }
    }
  }

  /// Sends [piece], holding its tail back and trickling it out for as long as
  /// [next] is still loading.
  Future<void> _writeWhileLoading(
    HttpResponse res,
    List<int> piece,
    Future<List<int>> next,
  ) async {
    var sent = max(0, piece.length - holdBackBytes);
    res.add(piece.sublist(0, sent));
    await res.flush();
    while (!await _readyWithin(next, dripEvery)) {
      final upTo = min(sent + dripBytes, piece.length);
      res.add(piece.sublist(sent, upTo));
      sent = upTo;
      await res.flush();
    }
    res.add(piece.sublist(sent));
  }

  static Future<bool> _readyWithin(Future<List<int>> chunk, Duration wait) async {
    try {
      await chunk.timeout(wait);
      return true;
    } on TimeoutException {
      return false;
    }
  }
}
