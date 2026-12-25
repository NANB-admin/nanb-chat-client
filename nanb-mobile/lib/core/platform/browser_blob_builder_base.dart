/// Assembles a large file in the browser out of pieces, without ever holding
/// the whole thing in the Dart heap: each [add]ed chunk is handed to the
/// browser as its own `Blob` straight away, and [finish] joins those Blobs by
/// reference (no copy) into one playable `blob:` URL.
abstract interface class BrowserBlobBuilder {
  /// Appends the next piece, in order.
  void add(List<int> chunk);

  /// Joins everything added so far into one `blob:` object URL, or null if the
  /// browser refused. The caller owns the URL (see `revokeObjectUrl`).
  String? finish(String mimeType);
}
