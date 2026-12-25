import 'dart:typed_data';

/// Opens several sealed-sender blobs in one call, off the UI isolate.
///
/// A narrow seam beside `SealOpener`: only a bridge that can hand the work to a
/// background isolate implements it, and callers fall back to one-by-one
/// `SealOpener.openSealed` when it is absent or when an entry comes back null.
abstract interface class BatchSealOpener {
  /// One result per entry of [sealed], in order. An entry that cannot be opened
  /// (wrong target, corrupt, tampered) is null rather than an error: the caller
  /// re-opens it individually so failure handling stays in one place.
  Future<List<Uint8List?>> openSealedBatch(List<List<int>> sealed);
}
