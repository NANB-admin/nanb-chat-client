import 'dart:convert';

/// Recognises a control payload this app version has no handler for, so it can
/// be dropped instead of shown as a message. Ask only AFTER every known decoder
/// has declined the body.
class UnknownControl {
  const UnknownControl._();

  static bool matches(String body) {
    if (!body.startsWith('{')) return false;
    try {
      final raw = jsonDecode(body);
      return raw is Map && raw['_control'] is String;
    } on FormatException {
      return false;
    }
  }
}
