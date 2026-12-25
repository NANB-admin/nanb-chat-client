import 'package:flutter/material.dart';

import '../../../app/design_tokens.dart';
import '../../../app/theme.dart';
import '../safety_number.dart';

/// The 60-digit safety number in its sunken box; dots while it loads.
class SafetyNumberCode extends StatelessWidget {
  const SafetyNumberCode({super.key, required this.number});

  final String? number;

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    final digits = number;
    final groups = digits == null
        ? List.filled(12, '\u00b7\u00b7\u00b7\u00b7\u00b7')
        : SafetyNumber.split(digits);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: t.sunken,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 12,
        runSpacing: 6,
        children: [
          for (final g in groups)
            Text(g, style: monoStyle(fontSize: 16, color: t.accent)),
        ],
      ),
    );
  }
}
