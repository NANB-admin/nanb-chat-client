import 'dart:io';

import 'media_chunk_source.dart';

/// [MediaChunkSource] over a plaintext temp file this app owns (the cache copy
/// of a video shared from another app). [release] deletes the file.
class FileChunkSource implements MediaChunkSource {
  FileChunkSource(this._file);

  final File _file;

  @override
  Future<int> length() => _file.length();

  @override
  Future<List<int>> read(int start, int end) async {
    final handle = await _file.open();
    try {
      await handle.setPosition(start);
      return await handle.read(end - start);
    } finally {
      await handle.close();
    }
  }

  @override
  Future<void> release() async {
    try {
      await _file.delete();
    } catch (_) {/* best-effort */}
  }
}
