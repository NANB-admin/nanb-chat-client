import 'dart:async';

import '../../../core/platform/browser_blob_builder.dart';

/// Lets the chunk downloader write into a [BrowserBlobBuilder] the same way it
/// writes into a file sink on mobile.
class BlobBuilderSink implements StreamSink<List<int>> {
  BlobBuilderSink(this._builder);

  final BrowserBlobBuilder _builder;

  @override
  void add(List<int> event) => _builder.add(event);

  @override
  void addError(Object error, [StackTrace? stackTrace]) {}

  @override
  Future<void> addStream(Stream<List<int>> stream) async {
    await for (final chunk in stream) {
      add(chunk);
    }
  }

  @override
  Future<void> close() async {}

  @override
  Future<void> get done async {}
}
