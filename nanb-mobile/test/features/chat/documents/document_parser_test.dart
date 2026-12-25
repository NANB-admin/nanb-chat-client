import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/documents/document_parser.dart';
import 'package:nanb_chat/features/chat/models/doc_block.dart';

List<int> _zip(Map<String, String> files) {
  final a = Archive();
  files.forEach((n, c) => a.addFile(ArchiveFile(n, utf8.encode(c).length, utf8.encode(c))));
  return ZipEncoder().encode(a)!;
}

const _w = 'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"';

void main() {
  test('docx heading keeps its level', () {
    final bytes = _zip({
      'word/document.xml':
          '<w:document $_w><w:body><w:p><w:pPr><w:pStyle w:val="Heading1"/></w:pPr><w:r><w:t>Title</w:t></w:r></w:p></w:body></w:document>',
    });
    final p = DocumentParser.parse('a.docx', bytes)!.blocks.single as DocParagraph;
    expect([p.text, p.headingLevel], ['Title', 1]);
  });

  test('docx table rows are extracted', () {
    final bytes = _zip({
      'word/document.xml':
          '<w:document $_w><w:body><w:tbl><w:tr><w:tc><w:p><w:r><w:t>A</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>B</w:t></w:r></w:p></w:tc></w:tr></w:tbl></w:body></w:document>',
    });
    final t = DocumentParser.parse('a.docx', bytes)!.blocks.single as DocTable;
    expect(t.rows, [
      ['A', 'B']
    ]);
  });

  test('docx that is not a zip returns null', () {
    expect(DocumentParser.parse('a.docx', [1, 2, 3]), isNull);
  });

  test('xlsx resolves shared strings and sparse columns', () {
    final bytes = _zip({
      'xl/workbook.xml': '<workbook><sheets><sheet name="S1"/></sheets></workbook>',
      'xl/sharedStrings.xml': '<sst><si><t>hi</t></si></sst>',
      'xl/worksheets/sheet1.xml':
          '<worksheet><sheetData><row><c r="A1" t="s"><v>0</v></c><c r="C1"><v>5</v></c></row></sheetData></worksheet>',
    });
    final blocks = DocumentParser.parse('a.xlsx', bytes)!.blocks;
    expect((blocks.last as DocTable).rows.single, ['hi', '', '5']);
  });

  test('csv handles quoted commas', () {
    final t = DocumentParser.parse('a.csv', utf8.encode('a,"b,c"\n1,2\n'))!
        .blocks
        .single as DocTable;
    expect(t.rows.first, ['a', 'b,c']);
  });

  test('plain text is one paragraph', () {
    final p = DocumentParser.parse('n.txt', utf8.encode('hello'))!
        .blocks
        .single as DocParagraph;
    expect(p.text, 'hello');
  });

  test('unknown extension is not previewable', () {
    expect(DocumentParser.canPreview('a.exe'), isFalse);
  });
}
