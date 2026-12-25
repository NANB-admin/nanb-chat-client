import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:path_provider/path_provider.dart';

import 'media_chunk_source.dart';

/// [MediaChunkSource] over a picked [XFile]. `XFile.openRead` streams just the
/// requested range on both mobile (file) and web (blob slice), so this never
/// loads the whole file.
class XFileChunkSource implements MediaChunkSource {
  XFileChunkSource(
    this._file, {
    Future<Directory> Function()? tempDirProvider,
  }) : _tempDirProvider = tempDirProvider ?? getTemporaryDirectory;

  final XFile _file;
  final Future<Directory> Function() _tempDirProvider;

  @override
  Future<int> length() => _file.length();

  @override
  Future<List<int>> read(int start, int end) async {
    final out = BytesBuilder(copy: false);
    await for (final part in _file.openRead(start, end)) {
      out.add(part);
    }
    return out.takeBytes();
  }

  /// Deletes the picker's cache copy of the file — and ONLY a file that lives
  /// under the app's temp/cache directory, so an original the user owns can
  /// never be removed.
  @override
  Future<void> release() async {
    if (kIsWeb) return;
    try {
      final tmp = (await _tempDirProvider()).path;
      final f = File(_file.path);
      if (f.path.startsWith(tmp) && f.existsSync()) await f.delete();
    } catch (_) {/* best-effort */}
  }
}
