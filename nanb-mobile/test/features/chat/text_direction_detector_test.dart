import 'package:flutter/painting.dart' show TextDirection;
import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/services/text_direction_detector.dart';

void main() {
  test('Arabic text is RTL', () {
    expect(TextDirectionDetector.detect('مرحبا'), TextDirection.rtl);
  });

  test('Latin text is LTR', () {
    expect(TextDirectionDetector.detect('hello'), TextDirection.ltr);
  });

  test('leading digits and emoji are skipped to the first strong char', () {
    expect(TextDirectionDetector.detect('12 😀 مرحبا'), TextDirection.rtl);
  });

  test('empty text has no direction', () {
    expect(TextDirectionDetector.detect(''), isNull);
  });

  test('digits only has no direction', () {
    expect(TextDirectionDetector.detect('123'), isNull);
  });
}
