import 'dart:async';
import 'dart:math';

import '../models/chunk_manifest.dart';
import '../models/chunk_slice.dart';

/// Random access over a large (chunked) media object: maps byte offsets to
/// chunks, fetches + verifies a chunk only when asked, and keeps the last few in
/// memory (so a player re-reading nearby bytes doesn't re-download them).
///
/// Shared by the mobile loopback server and the browser service-worker bridge —
/// both just need "give me bytes a..b".
class ChunkRangeReader {
  ChunkRangeReader({
    required this.manifest,
    required this.fetchChunk,
    this.cachedChunks = 3,
  }) {
    var at = 0;
    for (final c in manifest.chunks) {
      _starts.add(at);
      at += c.size;
    }
  }

  final ChunkManifest manifest;
  final Future<List<int>> Function(int index) fetchChunk;
  final int cachedChunks;

  final List<int> _starts = [];
  final Map<int, Future<List<int>>> _cache = {};

  int get totalSize => manifest.totalSize;
  int get chunkCount => _starts.length;
  int chunkStart(int i) => _starts[i];
  int chunkEnd(int i) => _starts[i] + manifest.chunks[i].size - 1;

  Future<List<int>> chunk(int i) {
    final hit = _cache[i];
    if (hit != null) return hit;
    final f = fetchChunk(i);
    _cache[i] = f;
    f.catchError((Object _) {
      _cache.remove(i);
      return <int>[];
    });
    while (_cache.length > cachedChunks) {
      _cache.remove(_cache.keys.first);
    }
    return f;
  }

  /// Starts fetching [i] in the background (errors surface on the real read).
  void prefetch(int i) {
    if (i < chunkCount) unawaited(chunk(i).catchError((Object _) => <int>[]));
  }

  void clear() => _cache.clear();

  int chunkAt(int offset) {
    var lo = 0, hi = _starts.length - 1;
    while (lo < hi) {
      final mid = (lo + hi + 1) >> 1;
      if (_starts[mid] <= offset) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    return lo;
  }

  /// The bytes a `Range` header asks for, cut at the end of the first chunk it
  /// touches (a short 206 is valid, and the player simply asks again). Null when
  /// the range is malformed or unsatisfiable. A missing header means "from the
  /// start".
  Future<ChunkSlice?> slice(String? rangeHeader) async {
    final r = rangeHeader == null
        ? (0, totalSize - 1)
        : parseRange(rangeHeader, totalSize);
    if (r == null) return null;
    final i = chunkAt(r.$1);
    final end = min(r.$2, chunkEnd(i));
    final data = await chunk(i);
    prefetch(i + 1);
    final from = r.$1 - _starts[i];
    return ChunkSlice(
      start: r.$1,
      end: end,
      total: totalSize,
      bytes: data.sublist(from, end - _starts[i] + 1),
    );
  }

  /// `bytes=a-b`, `bytes=a-`, `bytes=-n`. Null when malformed or unsatisfiable.
  static (int, int)? parseRange(String? header, int total) {
    if (header == null || !header.startsWith('bytes=') || header.contains(',')) {
      return null;
    }
    final parts = header.substring(6).split('-');
    if (parts.length != 2) return null;
    final a = int.tryParse(parts[0]);
    final b = int.tryParse(parts[1]);
    if (a == null && b != null) {
      if (b <= 0) return null;
      return (max(0, total - b), total - 1);
    }
    if (a == null || a >= total) return null;
    return (a, b == null ? total - 1 : min(b, total - 1));
  }
}
