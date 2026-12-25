import 'package:flutter/material.dart';

/// Asks before switching built-in Tor on or off, spelling out what changes.
/// True only if the user confirms.
Future<bool> confirmTorSwitch(
  BuildContext context, {
  required bool enabling,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(enabling ? 'Turn on Tor?' : 'Turn off Tor?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (enabling) ...const [
              Text('• Your connection will be more private and secure.'),
              SizedBox(height: 8),
              Text('• Your connection will be a little slower.'),
              SizedBox(height: 8),
              Text(
                '• Calls are not routed through Tor: during a call, our relay '
                'can still see your IP address.',
              ),
            ] else
              const Text(
                '• This reduces your privacy: your device\'s IP address can be '
                'seen by the server and anyone watching your network.',
              ),
            const SizedBox(height: 8),
            Text(
              '• The app has to reconnect ${enabling ? 'over' : 'without'} Tor. '
              'Any active call will be dropped.',
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(enabling ? 'Turn on' : 'Turn off'),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}
