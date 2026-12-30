import 'media_chunk_source.dart';

/// One source feeding several uploads (the same video shared into several
/// chats). The underlying source is released only once every upload is done.
class SharedChunkSource implements MediaChunkSource {
  SharedChunkSource(this._inner, {required int holders}) : _holders = holders;

  final MediaChunkSource _inner;
  int _holders;

  @override
  Future<int> length() => _inner.length();

  @override
  Future<List<int>> read(int start, int end) => _inner.read(start, end);

  @override
  Future<void> release() async {
    _holders--;
    if (_holders == 0) await _inner.release();
  }
}
