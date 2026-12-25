import 'package:flutter/material.dart';

/// The 44px round button used in the chat-list and People headers.
class CircleActionButton extends StatelessWidget {
  const CircleActionButton({
    super.key,
    required this.tooltip,
    required this.fill,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final Color fill;
  final Widget icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: fill,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox.square(dimension: 44, child: Center(child: icon)),
        ),
      ),
    );
  }
}
