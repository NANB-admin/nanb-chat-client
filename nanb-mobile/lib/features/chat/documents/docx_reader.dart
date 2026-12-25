import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import '../models/doc_block.dart';

/// Extracts headings, paragraphs, list items and tables from a .docx.
/// Text only — images and formatting are not rendered.
class DocxReader {
  const DocxReader._();

  static List<DocBlock>? read(List<int> bytes) {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } catch (_) {
      return null;
    }
    final entry = archive.findFile('word/document.xml');
    if (entry == null) return null;
    final XmlDocument doc;
    try {
      doc = XmlDocument.parse(
          utf8.decode(entry.content as List<int>, allowMalformed: true));
    } catch (_) {
      return null;
    }
    final body = doc.findAllElements('w:body').firstOrNull;
    if (body == null) return null;
    final blocks = <DocBlock>[];
    for (final el in body.childElements) {
      if (el.name.qualified == 'w:p') {
        final p = _paragraph(el);
        if (p != null) blocks.add(p);
      } else if (el.name.qualified == 'w:tbl') {
        final rows = <List<String>>[];
        for (final tr in el.findAllElements('w:tr')) {
          rows.add([
            for (final tc in tr.childElements.where(
                (c) => c.name.qualified == 'w:tc'))
              tc.findAllElements('w:p').map(_text).join('\n').trim(),
          ]);
        }
        if (rows.isNotEmpty) blocks.add(DocTable(rows));
      }
    }
    return blocks;
  }

  static DocParagraph? _paragraph(XmlElement p) {
    final text = _text(p);
    if (text.trim().isEmpty) return null;
    final style = p
            .findAllElements('w:pStyle')
            .firstOrNull
            ?.getAttribute('w:val')
            ?.toLowerCase() ??
        '';
    var level = 0;
    if (style == 'title') {
      level = 1;
    } else if (style.startsWith('heading')) {
      level = (int.tryParse(style.substring(7)) ?? 2).clamp(1, 3);
    }
    final list = p.findAllElements('w:numPr').isNotEmpty;
    return DocParagraph(text, headingLevel: level, listItem: list);
  }

  static String _text(XmlElement p) {
    final b = StringBuffer();
    for (final n in p.descendantElements) {
      switch (n.name.qualified) {
        case 'w:t':
          b.write(n.innerText);
        case 'w:tab':
          b.write('\t');
        case 'w:br':
          b.write('\n');
      }
    }
    return b.toString();
  }
}
