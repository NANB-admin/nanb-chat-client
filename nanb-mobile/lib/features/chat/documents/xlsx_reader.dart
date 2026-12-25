import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import '../models/doc_block.dart';

/// Reads the sheets of an .xlsx as plain tables (values only, no formulas or
/// formatting). Large sheets are cut to [maxRows] x [maxCols].
class XlsxReader {
  const XlsxReader._();

  static const int maxRows = 500;
  static const int maxCols = 40;

  /// Returns the blocks and whether anything was cut, or null if not a workbook.
  static ({List<DocBlock> blocks, bool truncated})? read(List<int> bytes) {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } catch (_) {
      return null;
    }
    XmlDocument? xml(String path) {
      final f = archive.findFile(path);
      if (f == null) return null;
      try {
        return XmlDocument.parse(
            utf8.decode(f.content as List<int>, allowMalformed: true));
      } catch (_) {
        return null;
      }
    }

    final workbook = xml('xl/workbook.xml');
    if (workbook == null) return null;
    final shared = <String>[
      for (final si
          in xml('xl/sharedStrings.xml')?.findAllElements('si') ?? const <XmlElement>[])
        si.findAllElements('t').map((t) => t.innerText).join(),
    ];
    final names = [
      for (final s in workbook.findAllElements('sheet'))
        s.getAttribute('name') ?? 'Sheet',
    ];
    final blocks = <DocBlock>[];
    var truncated = false;
    for (var i = 0; i < names.length; i++) {
      final sheet = xml('xl/worksheets/sheet${i + 1}.xml');
      if (sheet == null) continue;
      final rows = <List<String>>[];
      for (final row in sheet.findAllElements('row')) {
        if (rows.length >= maxRows) {
          truncated = true;
          break;
        }
        final cells = <String>[];
        for (final c in row.findAllElements('c')) {
          final col = _column(c.getAttribute('r') ?? '');
          if (col >= maxCols) {
            truncated = true;
            continue;
          }
          while (cells.length < col) {
            cells.add('');
          }
          cells.add(_value(c, shared));
        }
        rows.add(cells);
      }
      blocks.add(DocParagraph(names[i], headingLevel: 2));
      if (rows.isNotEmpty) blocks.add(DocTable(rows));
    }
    return (blocks: blocks, truncated: truncated);
  }

  static String _value(XmlElement c, List<String> shared) {
    final type = c.getAttribute('t');
    if (type == 'inlineStr') return c.findAllElements('t').map((t) => t.innerText).join();
    final v = c.findElements('v').firstOrNull?.innerText ?? '';
    if (type == 's') {
      final i = int.tryParse(v);
      return i != null && i >= 0 && i < shared.length ? shared[i] : '';
    }
    if (type == 'b') return v == '1' ? 'TRUE' : 'FALSE';
    return v;
  }

  /// "C7" -> 2 (zero-based column index).
  static int _column(String ref) {
    var n = 0;
    for (final u in ref.codeUnits) {
      if (u >= 65 && u <= 90) {
        n = n * 26 + (u - 64);
      } else {
        break;
      }
    }
    return n == 0 ? 0 : n - 1;
  }
}
