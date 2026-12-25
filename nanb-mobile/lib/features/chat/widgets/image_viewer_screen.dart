import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../services/gallery_saver.dart';

/// Full-screen view of a decrypted image: pinch/double-tap to zoom, drag to pan,
/// tap the close button to leave.
class ImageViewerScreen extends StatelessWidget {
  const ImageViewerScreen({
    super.key,
    required this.bytes,
    this.filename,
    this.envelopeId,
  });

  final Uint8List bytes;

  /// Name used when saving. With [envelopeId] it enables the save button.
  final String? filename;
  final String? envelopeId;

  /// Pushes the viewer over the current route. Pass the message's
  /// [envelopeId] (and [filename]) to offer saving from full screen.
  static Future<void> open(
    BuildContext context,
    Uint8List bytes, {
    String? filename,
    String? envelopeId,
  }) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => ImageViewerScreen(
          bytes: bytes,
          filename: filename,
          envelopeId: envelopeId,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: InteractiveViewer(
              minScale: 1,
              maxScale: 6,
              child: SizedBox.fromSize(
                size: MediaQuery.sizeOf(context),
                // Natural size; only shrunk when larger than the screen.
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Image.memory(bytes),
                ),
              ),
            ),
          ),
          // Positioned, so StackFit.expand doesn't stretch the button over the
          // whole screen (which centred the icon and made any tap on the image
          // close the viewer).
          Positioned(
            top: 0,
            left: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: IconButton(
                  tooltip: 'Close',
                  icon: const Icon(Icons.close, color: Colors.white),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              ),
            ),
          ),
          if (envelopeId != null)
            Positioned(
              top: 0,
              right: 0,
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: IconButton(
                    tooltip: 'Save to gallery',
                    icon: const Icon(Icons.download, color: Colors.white),
                    onPressed: () => GallerySaver.save(
                      context,
                      loadBytes: () async => bytes,
                      filename: filename ?? 'image-$envelopeId',
                      envelopeId: envelopeId!,
                      isImage: true,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
