import 'dart:convert';

import '../models/doc_block.dart';
import '../models/document_content.dart';
import 'docx_reader.dart';
import 'xlsx_reader.dart';

/// Turns an attachment's bytes into something the in-app viewer can render.
class DocumentParser {
  const DocumentParser._();

  static const _textExts = {
    'txt', 'md', 'log', 'json', 'xml', 'yaml', 'yml', 'ini', 'rtf',
  };
  static const int maxTextChars = 200000;

  /// True when [filename] is a type the viewer can show.
  static bool canPreview(String filename) => _ext(filename).isNotEmpty &&
      (_textExts.contains(_ext(filename)) ||
          const {'docx', 'xlsx', 'csv'}.contains(_ext(filename)));

  /// Null when the file isn't previewable or is corrupt.
  static DocumentContent? parse(String filename, List<int> bytes) {
    switch (_ext(filename)) {
      case 'docx':
        final blocks = DocxReader.read(bytes);
        return blocks == null ? null : DocumentContent(blocks);
      case 'xlsx':
        final r = XlsxReader.read(bytes);
        return r == null
            ? null
            : DocumentContent(r.blocks, truncated: r.truncated);
      case 'csv':
        return _csv(_decode(bytes));
      default:
        if (!_textExts.contains(_ext(filename))) return null;
        final text = _decode(bytes);
        final cut = text.length > maxTextChars;
        return DocumentContent(
          [DocParagraph(cut ? text.substring(0, maxTextChars) : text)],
          truncated: cut,
        );
    }
  }

  static String _ext(String f) {
    final i = f.lastIndexOf('.');
    return i < 0 ? '' : f.substring(i + 1).toLowerCase();
  }

  static String _decode(List<int> b) => utf8.decode(b, allowMalformed: true);

  static DocumentContent _csv(String text) {
    final rows = <List<String>>[];
    var row = <String>[];
    final cell = StringBuffer();
    var quoted = false;
    void endCell() {
      row.add(cell.toString());
      cell.clear();
    }

    void endRow() {
      endCell();
      rows.add(row);
      row = <String>[];
    }

    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      if (quoted) {
        if (ch == '"') {
          if (i + 1 < text.length && text[i + 1] == '"') {
            cell.write('"');
            i++;
          } else {
            quoted = false;
          }
        } else {
          cell.write(ch);
        }
      } else if (ch == '"') {
        quoted = true;
      } else if (ch == ',') {
        endCell();
      } else if (ch == '\n') {
        endRow();
      } else if (ch != '\r') {
        cell.write(ch);
      }
      if (rows.length >= 500) {
        return DocumentContent([DocTable(rows)], truncated: true);
      }
    }
    if (cell.isNotEmpty || row.isNotEmpty) endRow();
    return DocumentContent([DocTable(rows)]);
  }
}
