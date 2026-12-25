import 'package:flutter/material.dart';

import '../../../app/design_tokens.dart';
import '../models/doc_block.dart';
import '../models/document_content.dart';
import 'document_parser.dart';

/// In-app preview of a received document (docx / xlsx / csv / text). The file
/// is decrypted by [load] and parsed locally; nothing leaves the device.
class DocumentViewerScreen extends StatefulWidget {
  const DocumentViewerScreen({
    super.key,
    required this.filename,
    required this.load,
    this.onDownload,
  });

  final String filename;
  final Future<List<int>?> Function() load;

  /// Saves/opens the original file (the pre-viewer behaviour).
  final VoidCallback? onDownload;

  @override
  State<DocumentViewerScreen> createState() => _DocumentViewerScreenState();
}

class _DocumentViewerScreenState extends State<DocumentViewerScreen> {
  late final Future<DocumentContent?> _content = _open();

  Future<DocumentContent?> _open() async {
    final bytes = await widget.load();
    if (bytes == null) return null;
    return DocumentParser.parse(widget.filename, bytes);
  }

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    return Scaffold(
      backgroundColor: t.bg,
      appBar: AppBar(
        title: Text(widget.filename, overflow: TextOverflow.ellipsis),
        actions: [
          if (widget.onDownload != null)
            IconButton(
              tooltip: 'Save / open original',
              icon: const Icon(Icons.download_outlined),
              onPressed: widget.onDownload,
            ),
        ],
      ),
      body: FutureBuilder<DocumentContent?>(
        future: _content,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final c = snap.data;
          if (c == null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'This file can’t be previewed. Use the download button to open it.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: t.text),
                ),
              ),
            );
          }
          return SelectionArea(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (final b in c.blocks) _block(context, t, b),
                if (c.truncated)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text('Preview shortened — download for the full file.',
                        style: TextStyle(color: t.text.withValues(alpha: 0.6))),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _block(BuildContext context, DesignTokens t, DocBlock b) {
    switch (b) {
      case DocParagraph():
        final size = switch (b.headingLevel) {
          1 => 24.0,
          2 => 20.0,
          3 => 17.0,
          _ => 15.0,
        };
        return Padding(
          padding: EdgeInsets.only(
              bottom: 8, top: b.headingLevel > 0 ? 8 : 0, left: b.listItem ? 12 : 0),
          child: Text(
            b.listItem ? '•  ${b.text}' : b.text,
            style: TextStyle(
              fontSize: size,
              height: 1.4,
              color: t.text,
              fontWeight: b.headingLevel > 0 ? FontWeight.w600 : null,
            ),
          ),
        );
      case DocTable():
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Table(
              defaultColumnWidth: const IntrinsicColumnWidth(),
              border: TableBorder.all(color: t.border),
              children: [
                for (final r in b.rows)
                  TableRow(children: [
                    for (final cell in r)
                      Padding(
                        padding: const EdgeInsets.all(6),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 260),
                          child: Text(cell,
                              style: TextStyle(fontSize: 13, color: t.text)),
                        ),
                      ),
                  ]),
              ],
            ),
          ),
        );
    }
  }
}
