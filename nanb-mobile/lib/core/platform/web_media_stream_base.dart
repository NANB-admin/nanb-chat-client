import '../../features/chat/models/chunk_slice.dart';

/// Answers one `Range` request for a stream: the verified bytes, or null when
/// the range is unsatisfiable. May throw when a chunk can't be fetched.
typedef RangeSliceReader = Future<ChunkSlice?> Function(String? rangeHeader);

/// A large video exposed to a `<video>` element at [url] (same-origin), served
/// progressively through the media service worker.
abstract interface class WebMediaStream {
  String get url;

  Future<void> close();
}
