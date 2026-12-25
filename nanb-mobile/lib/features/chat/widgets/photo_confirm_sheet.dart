import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../app/widgets/app_sheet.dart';
import '../../../app/widgets/sheet_primary_button.dart';
import 'photo_confirm_row.dart';

/// Confirms one photo or GIF before it is sent. Returns the caption on Send and
/// null when the sheet is left any other way.
class PhotoConfirmSheet extends StatefulWidget {
  const PhotoConfirmSheet({
    super.key,
    required this.bytes,
    required this.mimeType,
    this.fileName,
    this.source = 'Photo library',
    this.initialCaption = '',
  });

  final Uint8List bytes;
  final String mimeType;
  final String? fileName;

  /// Where the image came from, e.g. "Camera".
  final String source;
  final String initialCaption;

  static Future<String?> show(
    BuildContext context, {
    required Uint8List bytes,
    required String mimeType,
    String? fileName,
    String source = 'Photo library',
    String initialCaption = '',
  }) =>
      showAppSheet<String>(
        context,
        builder: (_) => PhotoConfirmSheet(
          bytes: bytes,
          mimeType: mimeType,
          fileName: fileName,
          source: source,
          initialCaption: initialCaption,
        ),
      );

  @override
  State<PhotoConfirmSheet> createState() => _PhotoConfirmSheetState();
}

class _PhotoConfirmSheetState extends State<PhotoConfirmSheet> {
  late final _caption = TextEditingController(text: widget.initialCaption);

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isGif = widget.mimeType == 'image/gif';
    final format = widget.mimeType.split('/').last.toUpperCase();
    return AppSheet(
      title: isGif ? 'Send GIF' : 'Choose a photo',
      onBack: () => Navigator.of(context).pop(),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PhotoConfirmRow(
            bytes: widget.bytes,
            name: widget.fileName ?? (isGif ? 'GIF' : 'Photo'),
            detail: '${widget.source} \u00b7 $format',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _caption,
            keyboardType: TextInputType.multiline,
            textInputAction: TextInputAction.newline,
            textCapitalization: TextCapitalization.sentences,
            minLines: 1,
            maxLines: 4,
            decoration: InputDecoration(
              hintText: 'Add a caption\u2026',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SheetPrimaryButton(
            label: isGif ? 'Send GIF' : 'Send photo',
            onPressed: () => Navigator.of(context).pop(_caption.text.trim()),
          ),
        ],
      ),
    );
  }
}
