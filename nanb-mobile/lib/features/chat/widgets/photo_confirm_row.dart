import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../app/design_tokens.dart';

/// The chosen photo's thumbnail, name and origin. Tapping it enlarges it.
class PhotoConfirmRow extends StatelessWidget {
  const PhotoConfirmRow({
    super.key,
    required this.bytes,
    required this.name,
    required this.detail,
  });

  final Uint8List bytes;
  final String name;
  final String detail;

  void _enlarge(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialog) => GestureDetector(
        onTap: () => Navigator.of(dialog).pop(),
        child: InteractiveViewer(
          maxScale: 6,
          child: Center(child: Image.memory(bytes, errorBuilder: _broken)),
        ),
      ),
    );
  }

  static Widget _broken(BuildContext context, Object error, StackTrace? stack) =>
      const Icon(Icons.broken_image_outlined);

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    return Material(
      color: t.surfaceAlt,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _enlarge(context),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.memory(
                  bytes,
                  width: 44,
                  height: 44,
                  fit: BoxFit.cover,
                  errorBuilder: _broken,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: t.text,
                      ),
                    ),
                    Text(
                      detail,
                      style: TextStyle(fontSize: 12, color: t.textMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
