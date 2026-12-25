/// One renderable block of a previewed document.
sealed class DocBlock {
  const DocBlock();
}

/// A paragraph. [headingLevel] 0 = body text, 1..3 = heading sizes.
class DocParagraph extends DocBlock {
  const DocParagraph(this.text, {this.headingLevel = 0, this.listItem = false});

  final String text;
  final int headingLevel;
  final bool listItem;
}

/// A table (a Word table or a spreadsheet sheet).
class DocTable extends DocBlock {
  const DocTable(this.rows);

  final List<List<String>> rows;
}
