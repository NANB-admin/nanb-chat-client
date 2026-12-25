import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/app/inter_style.dart';

void main() {
  test('interStyle uses the bundled Inter family', () {
    expect(interStyle(fontSize: 12).fontFamily, 'Inter');
  });

  test('interStyle applies the given size', () {
    expect(interStyle(fontSize: 12).fontSize, 12);
  });

  test('interStyle applies the given colour', () {
    expect(interStyle(fontSize: 12, color: Colors.red).color, Colors.red);
  });
}
