import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:nanb_chat/features/chat/services/xfile_chunk_source.dart';

void main() {
  late Directory cacheDir;
  late Directory otherDir;
  final bytes = List<int>.generate(100, (i) => i);

  setUp(() {
    cacheDir = Directory.systemTemp.createTempSync('nanb_cache');
    otherDir = Directory.systemTemp.createTempSync('nanb_other');
  });

  tearDown(() {
    cacheDir.deleteSync(recursive: true);
    otherDir.deleteSync(recursive: true);
  });

  File write(Directory dir) =>
      File('${dir.path}${Platform.pathSeparator}video.mp4')
        ..writeAsBytesSync(bytes);

  XFileChunkSource sourceFor(File f) =>
      XFileChunkSource(XFile(f.path), tempDirProvider: () async => cacheDir);

  group('XFileChunkSource', () {
    test('reports the file length', () async {
      final s = sourceFor(write(cacheDir));

      expect(await s.length(), 100);
    });

    test('reads exactly the requested range', () async {
      final s = sourceFor(write(cacheDir));

      expect(await s.read(10, 20), bytes.sublist(10, 20));
    });

    test('reads the final partial range', () async {
      final s = sourceFor(write(cacheDir));

      expect(await s.read(90, 100), bytes.sublist(90, 100));
    });

    test('release deletes a picker copy that lives in the cache directory',
        () async {
      final f = write(cacheDir);

      await sourceFor(f).release();

      expect(f.existsSync(), isFalse);
    });

    test('release never deletes a file outside the cache directory', () async {
      final f = write(otherDir);

      await sourceFor(f).release();

      expect(f.existsSync(), isTrue);
    });

    test('release on a file that is already gone does not throw', () async {
      final f = write(cacheDir)..deleteSync();

      await sourceFor(f).release();
    });
  });
}
