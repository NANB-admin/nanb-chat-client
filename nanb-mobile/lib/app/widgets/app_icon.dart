import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// A glyph from the redesign's icon set (`assets/icons/`, Heroicons).
class AppIcon extends StatelessWidget {
  const AppIcon(this.name, {super.key, this.size = 24, this.color});

  /// File name under `assets/icons/`, without the `.svg`.
  final String name;
  final double size;

  /// Tint; null keeps the colours drawn in the file.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tint = color;
    return SvgPicture.asset(
      'assets/icons/$name.svg',
      width: size,
      height: size,
      colorFilter:
          tint == null ? null : ColorFilter.mode(tint, BlendMode.srcIn),
    );
  }
}
