import 'recovery_phrase.dart';
import 'recovery_phrase_storage.dart';
import 'session_repository.dart';

/// Decides whether a recovery phrase typed on this device belongs to the
/// account whose session a non-destructive sign-out kept here.
///
/// This is what lets "sign back in with my recovery phrase" RESUME the kept
/// session (same device id, chats, keys and stickers intact) instead of
/// running a full restore, which mints a brand-new device and starts from an
/// empty history. The check is purely local: the phrase is compared against
/// the copy saved at sign-up / restore, no network and no key derivation.
class KeptSessionMatcher {
  KeptSessionMatcher({
    required SessionRepository sessions,
    required RecoveryPhraseStorage phraseStorage,
  })  : _sessions = sessions,
        _phraseStorage = phraseStorage;

  final SessionRepository _sessions;
  final RecoveryPhraseStorage _phraseStorage;

  /// Whether a recovery phrase is saved on this device to check against.
  /// Older accounts may have none.
  Future<bool> hasStoredPhrase() async {
    final stored = await _phraseStorage.read();
    return stored != null && stored.trim().isNotEmpty;
  }

  /// Whether [phrase] is the recovery phrase saved on this device, ignoring
  /// casing and whitespace. False when no phrase is saved.
  Future<bool> phraseMatches(String phrase) async {
    final stored = await _phraseStorage.read();
    if (stored == null || stored.trim().isEmpty) return false;
    return RecoveryPhrase.normalize(stored) == RecoveryPhrase.normalize(phrase);
  }

  /// Whether [username] + [phrase] identify the session kept on this device by
  /// a manual sign-out. Requires the manual sign-out gate: a session left
  /// behind by a server-forced sign-out (revoked device) must not be resumed,
  /// because the server would just reject it again.
  Future<bool> matchesKeptSession({
    required String username,
    required String phrase,
  }) async {
    if (!await _sessions.isSignedOut()) return false;
    final session = await _sessions.current();
    if (session == null) return false;
    if (_normalizeUsername(session.username) != _normalizeUsername(username)) {
      return false;
    }
    return phraseMatches(phrase);
  }

  static String _normalizeUsername(String username) =>
      username.trim().replaceAll(RegExp(r'^@'), '').toLowerCase();
}
