import 'doc_block.dart';

/// The text-level content of a document, ready to render.
class DocumentContent {
  const DocumentContent(this.blocks, {this.truncated = false});

  final List<DocBlock> blocks;

  /// True when a very large sheet/file was cut short for the preview.
  final bool truncated;
}
