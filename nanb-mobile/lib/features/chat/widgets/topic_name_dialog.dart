import 'package:flutter/material.dart';

import '../services/topic_service.dart';

/// Asks for a topic name. Resolves to null if cancelled.
Future<String?> showTopicNameDialog(BuildContext context,
        {String initial = ''}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _TopicNameDialog(initial: initial),
    );

class _TopicNameDialog extends StatefulWidget {
  const _TopicNameDialog({required this.initial});

  final String initial;

  @override
  State<_TopicNameDialog> createState() => _TopicNameDialogState();
}

class _TopicNameDialogState extends State<_TopicNameDialog> {
  late final _name = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    if (name.isNotEmpty) Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.initial.isEmpty ? 'New topic' : 'Rename topic'),
        content: TextField(
          controller: _name,
          autofocus: true,
          maxLength: TopicService.maxNameLength,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'e.g. Trip'),
          onSubmitted: (_) => _submit(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(onPressed: _submit, child: const Text('Save')),
        ],
      );
}
