import 'dart:convert';

/// Reply/quote reference carried as a one-line JSON header prepended to a
/// message's wire body: `{"_reply":{"id","who","preview"}}\n<actual body>`.
///
/// The quoted sender name + a short preview are denormalized into the ref so
/// the recipient can render the quoted bar without fetching the original
/// (which may have aged out of its retention window).
class ReplyRef {
  const ReplyRef({
    required this.envelopeId,
    required this.sender,
    required this.preview,
    this.cid,
  });

  final String envelopeId;
  final String sender;
  final String preview;

  /// The quoted message's stable `clientMsgId` (the sender's outbox id, which
  /// both parties and all of their devices store). [envelopeId] is only the
  /// REPLIER's per-device row id, so the other party (or the replier's other
  /// devices) can't find the original by it — they match on this instead.
  final String? cid;

  /// Composite stored in `replyToEnvelopeId` (no DB column added): the
  /// envelope id, plus `#<cid>` when known. Ids never contain `#`.
  String get storedId => cid == null ? envelopeId : '$envelopeId#$cid';

  /// Rebuilds a ref from a stored [storedId] composite.
  factory ReplyRef.fromStored(
    String stored, {
    required String sender,
    required String preview,
  }) {
    final i = stored.indexOf('#');
    return ReplyRef(
      envelopeId: i < 0 ? stored : stored.substring(0, i),
      cid: i < 0 || i == stored.length - 1 ? null : stored.substring(i + 1),
      sender: sender,
      preview: preview,
    );
  }

  /// The header line (including the trailing newline) to prepend to the body.
  String encodePrefix() =>
      '${jsonEncode({
            '_reply': {
              'id': envelopeId,
              'who': sender,
              'preview': preview,
              if (cid != null) 'cid': cid,
            },
          })}\n';

  /// If [wireBody] begins with a `{"_reply":...}` header line, returns the
  /// parsed ref plus the remaining body after the newline. Otherwise null
  /// (the body is a normal message). Fast-rejects non-matching bodies.
  static (ReplyRef, String)? split(String wireBody) {
    if (!wireBody.startsWith('{"_reply"')) return null;
    final nl = wireBody.indexOf('\n');
    if (nl < 0) return null;
    try {
      final m = jsonDecode(wireBody.substring(0, nl)) as Map<String, dynamic>;
      final r = m['_reply'] as Map<String, dynamic>;
      final id = r['id'], who = r['who'], preview = r['preview'];
      if (id is! String || who is! String || preview is! String) return null;
      return (
        ReplyRef(
          envelopeId: id,
          sender: who,
          preview: preview,
          cid: r['cid'] is String ? r['cid'] as String : null,
        ),
        wireBody.substring(nl + 1),
      );
    } catch (_) {
      return null;
    }
  }
}
