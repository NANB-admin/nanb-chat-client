import 'browser_blob_builder_base.dart';

/// Blobs only exist in a browser; the mobile/desktop builds assemble large
/// media into a temp file instead (see `MediaFileResolver`), so this is never
/// reached outside tests, which inject their own builder.
BrowserBlobBuilder createBrowserBlobBuilder() => _UnsupportedBlobBuilder();

class _UnsupportedBlobBuilder implements BrowserBlobBuilder {
  @override
  void add(List<int> chunk) =>
      throw UnsupportedError('Blob assembly is only available in a browser.');

  @override
  String? finish(String mimeType) =>
      throw UnsupportedError('Blob assembly is only available in a browser.');
}
