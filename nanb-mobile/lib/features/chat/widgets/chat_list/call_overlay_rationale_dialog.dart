import 'package:flutter/material.dart';

/// Explains the "display over other apps" permission; true when the user wants
/// to grant it.
Future<bool> askToAllowCallOverlay(BuildContext context) async {
  final allow = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Ring for calls'),
      content: const Text(
        'To show the full-screen call screen when someone calls you while '
        "you're using another app, allow Chat to display over other apps. "
        'Without it, incoming calls only appear as a notification.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('NOT NOW'),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('ALLOW'),
        ),
      ],
    ),
  );
  return allow == true;
}
