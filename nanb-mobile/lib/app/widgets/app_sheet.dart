import 'package:flutter/material.dart';

import '../design_tokens.dart';
import 'app_icon.dart';

/// Shows [builder]'s widget (normally an [AppSheet]) as the app's bottom sheet.
Future<T?> showAppSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool enableDrag = true,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    enableDrag: enableDrag,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x8F090E14),
    constraints: const BoxConstraints(maxWidth: 560),
    builder: builder,
  );
}

/// The shared sheet frame: rounded top, drag handle, title and close button.
class AppSheet extends StatelessWidget {
  const AppSheet({
    super.key,
    required this.title,
    required this.child,
    this.onBack,
  });

  final String title;
  final Widget child;

  /// Shows a back button before the title when set.
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    final back = onBack;
    return Material(
      color: t.surface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
              16, 8, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: t.handle,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  if (back != null) ...[
                    _SheetButton(
                        tooltip: 'Back',
                        onPressed: back,
                        child: Icon(Icons.chevron_left, color: t.textMuted)),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: back == null ? 24 : 20,
                        height: 1.25,
                        fontWeight: FontWeight.w600,
                        color: t.text,
                      ),
                    ),
                  ),
                  _SheetButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    child: AppIcon('close', size: 20, color: t.textMuted),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Flexible(child: SingleChildScrollView(child: child)),
            ],
          ),
        ),
      ),
    );
  }
}

class _SheetButton extends StatelessWidget {
  const _SheetButton({
    required this.tooltip,
    required this.onPressed,
    required this.child,
  });

  final String tooltip;
  final VoidCallback onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: child,
      style: IconButton.styleFrom(
        backgroundColor: DesignTokens.of(context).surfaceAlt,
        fixedSize: const Size.square(44),
      ),
    );
  }
}
