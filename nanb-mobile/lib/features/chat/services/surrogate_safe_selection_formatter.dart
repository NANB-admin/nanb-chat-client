import 'package:flutter/services.dart';

/// Keeps the caret out of the middle of a UTF-16 surrogate pair (an emoji).
///
/// In right-to-left text Android can report a tap as a caret between the two
/// halves of an emoji. The next typed character is then inserted inside the
/// pair, splitting it into two lone surrogates that render as `?`
/// (Arabic text, an emoji, then any character -> `?x?`).
///
/// A caret move is a selection-only update, which Flutter does not pass
/// through `TextInputFormatter`s, so this is applied from a controller
/// listener instead.
class SurrogateSafeSelection {
  const SurrogateSafeSelection._();

  /// Returns [value] with its selection snapped out of any surrogate pair, in
  /// the direction it moved from [previousOffset], or null if it needs no fix.
  static TextEditingValue? fix(TextEditingValue value, int previousOffset) {
    final sel = value.selection;
    if (!sel.isValid) return null;
    final base = _snap(value.text, sel.baseOffset, previousOffset);
    final extent = _snap(value.text, sel.extentOffset, previousOffset);
    if (base == sel.baseOffset && extent == sel.extentOffset) return null;
    return value.copyWith(
      selection: sel.copyWith(baseOffset: base, extentOffset: extent),
    );
  }

  static int _snap(String text, int offset, int previous) {
    if (offset <= 0 || offset >= text.length) return offset;
    final inPair = _isHigh(text.codeUnitAt(offset - 1)) &&
        _isLow(text.codeUnitAt(offset));
    if (!inPair) return offset;
    return offset < previous ? offset - 1 : offset + 1;
  }

  static bool _isHigh(int u) => u >= 0xD800 && u <= 0xDBFF;
  static bool _isLow(int u) => u >= 0xDC00 && u <= 0xDFFF;
}
