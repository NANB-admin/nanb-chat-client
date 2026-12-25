import 'package:flutter/material.dart';

/// Shown while messages are being selected to move.
class SelectionBar extends StatelessWidget {
  const SelectionBar({
    super.key,
    required this.count,
    required this.onMove,
    required this.onCancel,
  });

  final int count;
  final VoidCallback onMove;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          IconButton(
            tooltip: 'Cancel selection',
            icon: const Icon(Icons.close),
            onPressed: onCancel,
          ),
          Expanded(child: Text('$count selected')),
          TextButton.icon(
            onPressed: onMove,
            icon: const Icon(Icons.drive_file_move_outline),
            label: const Text('Move'),
          ),
        ],
      );
}
