import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/services/file_chunk_source.dart';

void main() {
  late Directory dir;
  late File file;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('file_chunk_source');
    file = File('${dir.path}/clip.mp4');
    await file.writeAsBytes(const [0, 1, 2, 3, 4, 5]);
  });

  tearDown(() => dir.delete(recursive: true));

  test('reports the length of the file', () async {
    expect(await FileChunkSource(file).length(), 6);
  });

  test('reads only the requested range', () async {
    expect(await FileChunkSource(file).read(2, 5), [2, 3, 4]);
  });

  test('release deletes the temp copy', () async {
    await FileChunkSource(file).release();
    expect(file.existsSync(), isFalse);
  });
}
