import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:gal/gal.dart';

import '../../../core/platform/browser_download.dart';
import '../media_file_opener.dart';
import 'temp_media_store.dart';

/// Saves a decrypted image/video to the device photo gallery (a browser file
/// download on web) and reports progress/outcome in a snackbar. Shared by the
/// chat bubble menu and the full-screen image/video viewers.
class GallerySaver {
  const GallerySaver._();

  /// [loadBytes] supplies the decrypted media; [filename] is sender-supplied
  /// and sanitised here; [envelopeId] names the temp file used for videos
  /// (gal's video API takes a path).
  static Future<void> save(
    BuildContext context, {
    required Future<List<int>?> Function() loadBytes,
    required String filename,
    required String envelopeId,
    required bool isImage,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (kIsWeb) {
        // No gallery in a browser (gal has no web implementation) — hand the
        // decrypted bytes to the browser as a normal file download.
        final webBytes = await loadBytes();
        final saved = webBytes != null &&
            await saveBytesAsDownload(
              webBytes,
              MediaFileOpener.sanitizeFilename(filename),
            );
        messenger.showSnackBar(
          SnackBar(content: Text(saved ? 'Downloaded' : 'Download failed.')),
        );
        return;
      }
      if (!await Gal.requestAccess()) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Gallery permission denied.')),
        );
        return;
      }
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Saving…'),
          duration: Duration(seconds: 30),
        ),
      );
      final bytes = await loadBytes();
      if (bytes == null) {
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          const SnackBar(content: Text('Couldn’t load media to save.')),
        );
        return;
      }
      if (isImage) {
        await Gal.putImageBytes(Uint8List.fromList(bytes), name: filename);
      } else {
        // Sanitize the sender-supplied filename (blocks path traversal) and
        // write under the sweepable TempMediaStore prefix, then delete the
        // decrypted copy once Gal has ingested it — the gallery keeps its own
        // copy, so this temp file must not linger as plaintext.
        final path = await TempMediaStoreImpl().allocate(
          envelopeId: envelopeId,
          label: MediaFileOpener.sanitizeFilename(filename),
        );
        final file = File(path);
        try {
          await file.writeAsBytes(bytes, flush: true);
          await Gal.putVideo(path);
        } finally {
          try {
            await file.delete();
          } catch (_) {/* best-effort; sweepAll reclaims a straggler */}
        }
      }
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(const SnackBar(content: Text('Saved to gallery')));
    } on GalException catch (e) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(content: Text('Save failed: ${e.type.message}')),
      );
    } catch (e) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(SnackBar(content: Text('Save failed: $e')));
    }
  }
}
