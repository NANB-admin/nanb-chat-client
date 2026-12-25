import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/models/sticker_clip.dart';
import 'package:nanb_chat/features/chat/services/sticker_clip_codec.dart';

/// The clip rides after the image, so every image format a sticker can be must
/// still decode (and to the same size) with the clip attached, which is what
/// keeps a client that predates clips showing the plain sticker.
void main() {
  final clip = StickerClip(bytes: List<int>.filled(4000, 9), durationMs: 3000);

  final images = <String, String>{
    'png':
      'iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAYAAADED76LAAAAFklEQVR4nGM8oaHxnwEPYM'
      'InOXwUAAArkgInPXEoqAAAAABJRU5ErkJggg==',
    'gif':
      'R0lGODdhCAAIAIEAAMgoKAAAAAAAAAAAACwAAAAACAAIAAAIDwABCBxIsKDBgwgTKkwYEA'
      'A7',
    'webp':
      'UklGRjoAAABXRUJQVlA4IC4AAACQAQCdASoIAAgAAUAmJaACdLoAA5gA/vCbQ/4DdfFtMv'
      '/ucD/uyf/2yf+pAAAA',
    'jpeg':
      '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHR'
      'ofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/2wBDAQkJCQwLDBgNDRgy'
      'IRwhMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMj'
      'L/wAARCAAIAAgDASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL'
      '/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0f'
      'AkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1'
      'dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1N'
      'XW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQF'
      'BgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRob'
      'HBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVm'
      'Z2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExc'
      'bHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwDl6KKK8c/R'
      'z//Z',
  };

  for (final entry in images.entries) {
    testWidgets('a ${entry.key} sticker still decodes with a clip attached',
        (tester) async {
      final plain = base64Decode(entry.value);
      final packed = StickerClipCodec.pack(plain, clip);
      await tester.runAsync(() async {
        final codec =
            await ui.instantiateImageCodec(Uint8List.fromList(packed));
        final frame = await codec.getNextFrame();
        expect(frame.image.width, 8);
        expect(frame.image.height, 8);
      });
    });
  }
}
