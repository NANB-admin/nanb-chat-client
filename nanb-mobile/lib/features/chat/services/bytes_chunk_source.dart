import 'media_chunk_source.dart';

/// [MediaChunkSource] over bytes already in memory (a forwarded video).
class BytesChunkSource implements MediaChunkSource {
  BytesChunkSource(this._bytes);

  final List<int> _bytes;

  @override
  Future<int> length() async => _bytes.length;

  @override
  Future<List<int>> read(int start, int end) async =>
      _bytes.sublist(start, end > _bytes.length ? _bytes.length : end);

  @override
  Future<void> release() async {}
}
