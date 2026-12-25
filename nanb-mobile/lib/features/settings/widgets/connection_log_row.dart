import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/design_tokens.dart';
import '../../../core/network/connection_log.dart';

/// Shows the content-free WebSocket / startup event trail (see [ConnectionLog])
/// in a dialog, with a Copy button, so a flapping "Connecting..." banner or a
/// slow app open can be diagnosed from a release build, where every print is
/// silenced.
class ConnectionLogRow extends StatelessWidget {
  const ConnectionLogRow({super.key});

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
      child: Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          style: TextButton.styleFrom(foregroundColor: t.accent),
          onPressed: () async {
            final log = await ConnectionLog.instance.read();
            if (!context.mounted) return;
            await showDialog<void>(
              context: context,
              builder: (ctx) => _LogDialog(log: log),
            );
          },
          child: const Text('View connection log'),
        ),
      ),
    );
  }
}

class _LogDialog extends StatelessWidget {
  const _LogDialog({required this.log});

  final String log;

  /// The newest lines are the interesting ones; the full trail is still copied.
  static const int _shownLines = 60;

  @override
  Widget build(BuildContext context) {
    final lines = log.split('\n');
    final shown = lines.length > _shownLines
        ? lines.sublist(lines.length - _shownLines)
        : lines;
    return AlertDialog(
      title: const Text('Connection log'),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: SelectableText(
            shown.join('\n'),
            style: const TextStyle(fontFamily: 'monospace', fontSize: 10),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () async {
            final messenger = ScaffoldMessenger.of(context);
            await Clipboard.setData(ClipboardData(text: log));
            messenger.showSnackBar(
                const SnackBar(content: Text('Connection log copied.')));
          },
          child: const Text('Copy'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
