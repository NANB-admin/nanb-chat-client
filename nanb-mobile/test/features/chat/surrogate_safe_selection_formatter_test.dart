import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/services/surrogate_safe_selection_formatter.dart';

void main() {
  const text = 'ب\u{1F601}'; // Arabic ba + emoji (3 UTF-16 units)

  TextEditingValue at(int offset) => TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: offset),
      );

  test('moves a caret inside an emoji to after it when moving forward', () {
    expect(SurrogateSafeSelection.fix(at(2), 1)!.selection.baseOffset, 3);
  });

  test('moves a caret inside an emoji to before it when moving back', () {
    expect(SurrogateSafeSelection.fix(at(2), 3)!.selection.baseOffset, 1);
  });

  test('needs no fix for a caret on a character boundary', () {
    expect(SurrogateSafeSelection.fix(at(1), 3), isNull);
  });

  test('needs no fix for a caret at the end of the text', () {
    expect(SurrogateSafeSelection.fix(at(3), 1), isNull);
  });
}
