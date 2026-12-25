import '../services/media_chunk_source.dart';
import 'chunked_upload_session.dart';
import 'message_kind.dart';
import 'reply_ref.dart';

/// One queued outbound media upload. The optimistic outbox bubble already lives
/// under [outboxId] when this is pushed onto the upload stack — the worker fills
/// in the descriptor on success and runs the encrypt + submit step. Plaintext
/// [bytes] stay in memory until the worker either finishes (then cached under
/// the server envelope id) or fails (kept so a long-press retry can re-enqueue).
class PendingUpload {
  PendingUpload({
    required this.outboxId,
    required this.conversationId,
    required this.myDeviceId,
    required this.kind,
    this.bytes,
    this.source,
    this.session,
    required this.mimeType,
    required this.bodyForUI,
    this.filename,
    this.waveform,
    this.durationMs,
    this.forwarded = false,
    this.replyRef,
  });

  final String outboxId;
  final String conversationId;
  final String myDeviceId;
  final MessageKind kind;
  /// The whole plaintext, for media small enough to hold in memory. Null for a
  /// large upload, which streams from [source] instead.
  final List<int>? bytes;

  /// Streaming source for a LARGE upload (chunked, never fully in memory).
  final MediaChunkSource? source;

  /// Resume state for a large upload — survives a failed attempt so the retry
  /// skips chunks that already landed.
  final ChunkedUploadSession? session;
  final String mimeType;
  final String bodyForUI;
  final String? filename;
  final List<int>? waveform;
  final int? durationMs;

  /// True when this media message was forwarded from another conversation —
  /// the worker prepends the [ForwardMarker] header to the wire body.
  final bool forwarded;

  /// The message this media is a reply to; the worker prepends its header.
  final ReplyRef? replyRef;
}
