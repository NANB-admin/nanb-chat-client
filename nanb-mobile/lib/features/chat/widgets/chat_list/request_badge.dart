import 'package:flutter/material.dart';

import '../../../../app/design_tokens.dart';

/// Marker for a pending message request (an inbound chat from a sender the
/// user never contacted), accepted or rejected from the chat thread.
class RequestBadge extends StatelessWidget {
  const RequestBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: t.warn),
      ),
      child: Text(
        'REQUEST',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: t.warn,
        ),
      ),
    );
  }
}
