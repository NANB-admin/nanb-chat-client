import 'package:flutter/material.dart';

/// True when the user confirms wiping the unreadable on-disk database.
Future<bool> confirmResetLocalData(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    // The buttons close the DIALOG through its own context: the chat list sits
    // on a nested navigator, and popping that would remove it.
    builder: (dialogContext) => AlertDialog(
      title: const Text('Reset local data?'),
      content: const Text(
        "This device's saved message history is unreadable and can't be "
        'recovered. Resetting clears it so messages can save again. Your '
        'account and recovery phrase are unaffected, and messages still on '
        'the server re-sync.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Reset'),
        ),
      ],
    ),
  );
  return ok == true;
}
