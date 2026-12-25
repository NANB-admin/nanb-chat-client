import 'package:flutter/material.dart';

import '../../../../app/design_tokens.dart';

/// The large title of a home screen ("Chats", "People").
class ScreenTitle extends StatelessWidget {
  const ScreenTitle(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 24,
        height: 32 / 24,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.6,
        color: DesignTokens.of(context).text,
      ),
    );
  }
}
