import 'dart:typed_data';

import '../../../core/models/envelope.dart' as wire;

/// Opens a page of sealed-sender envelopes ahead of the receive loop.
///
/// The outer open is pure-Dart crypto that used to run inline on the UI isolate
/// for each envelope in turn, adding its full cost to the serial per-message
/// path. Here the blobs are opened in small chunks through [openBatch] (a
/// background isolate in production) while the loop is busy with the previous
/// envelopes' native decrypt and database write, so by the time the loop reaches
/// an envelope its outer layer is usually already open.
///
/// Purely an accelerator. Anything it cannot open resolves to null and the
/// caller opens that envelope the ordinary way, so failure handling, the
/// inner-type policy and ack decisions all stay where they were. Chunks run one
/// after another, never concurrently, so at most one extra isolate is ever busy.
class SealedPrefetcher {
  SealedPrefetcher({
    required Future<List<Uint8List?>> Function(List<List<int>> sealed)
        openBatch,
    this.chunkSize = 8,
  }) : _openBatch = openBatch;

  final Future<List<Uint8List?>> Function(List<List<int>> sealed) _openBatch;

  /// Blobs opened per background call. Small enough that the first envelope of a
  /// page is not held up waiting on the whole page.
  final int chunkSize;

  final Map<String, Future<Uint8List?>> _byId = {};
  Future<void> _tail = Future<void>.value();

  /// Starts opening [envelopes] in order. Safe to call repeatedly (each page).
  void prime(List<wire.Envelope> envelopes) {
    for (var start = 0; start < envelopes.length; start += chunkSize) {
      final end = start + chunkSize < envelopes.length
          ? start + chunkSize
          : envelopes.length;
      final chunk = envelopes.sublist(start, end);
      final run = _tail.then((_) => _openChunk(chunk));
      for (var i = 0; i < chunk.length; i++) {
        _byId[chunk[i].envelopeId] = run.then((r) => r[i]);
      }
      _tail = run.then((_) {});
    }
  }

  Future<List<Uint8List?>> _openChunk(List<wire.Envelope> chunk) async {
    try {
      final out = await _openBatch([for (final e in chunk) e.ciphertext]);
      if (out.length == chunk.length) return out;
    } catch (_) {/* fall through: every entry opens individually instead */}
    return List<Uint8List?>.filled(chunk.length, null);
  }

  /// The pending open for [envelopeId] (null when it was never primed), handing
  /// it over exactly once.
  Future<Uint8List?>? take(String envelopeId) => _byId.remove(envelopeId);

  /// Forgets anything not yet taken (a skipped envelope's plaintext must not
  /// linger).
  void clear() => _byId.clear();
}
