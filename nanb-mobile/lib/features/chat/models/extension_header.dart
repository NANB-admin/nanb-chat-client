import 'dart:convert';

/// A one-line JSON header for message metadata added after the first release:
/// `{"_ext":{…}}\n`. It carries the chat topic (`topic`). Anything a version
/// does not understand is stripped, so the message still shows normally.
///
/// It sits directly after `ClientMsgIdHeader`, the outermost header.
class ExtensionHeader {
  const ExtensionHeader._();

  /// The header for a message sent in topic [topicId].
  static String encodeTopic(String topicId) => '${jsonEncode({
        '_ext': {'topic': topicId},
      })}\n';

  /// The topic [wireBody] was sent in, or null for General.
  static String? topicOf(String wireBody) {
    if (strip(wireBody) == wireBody) return null;
    final header = jsonDecode(wireBody.substring(0, wireBody.indexOf('\n')));
    if (header case {'_ext': {'topic': final String topicId}}) return topicId;
    return null;
  }

  /// [wireBody] without its extension header, or unchanged if it has none.
  static String strip(String wireBody) {
    if (!wireBody.startsWith('{"_ext":')) return wireBody;
    final nl = wireBody.indexOf('\n');
    if (nl < 0) return wireBody;
    try {
      jsonDecode(wireBody.substring(0, nl));
    } on FormatException {
      return wireBody; // ordinary text that merely looks like a header
    }
    return wireBody.substring(nl + 1);
  }
}
