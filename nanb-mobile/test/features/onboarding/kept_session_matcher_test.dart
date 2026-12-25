import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/models/jwt_session.dart';
import 'package:nanb_chat/core/secure_storage/secure_storage.dart';
import 'package:nanb_chat/features/onboarding/kept_session_matcher.dart';
import 'package:nanb_chat/features/onboarding/recovery_phrase_storage.dart';
import 'package:nanb_chat/features/onboarding/session_repository.dart';

const _phrase = 'alpha bravo charlie delta echo foxtrot golf hotel india '
    'juliet kilo lima';

const _session = JwtSession(
  accountId: 'acc-1',
  deviceId: 'dev-1',
  jwt: 'header.payload.sig',
  username: 'alice',
);

void main() {
  late SessionRepository sessions;
  late RecoveryPhraseStorage phrases;
  late KeptSessionMatcher matcher;

  setUp(() {
    final storage = SecureStorageInMemory();
    sessions = SessionRepository(storage);
    phrases = RecoveryPhraseStorage(storage);
    matcher = KeptSessionMatcher(sessions: sessions, phraseStorage: phrases);
  });

  Future<void> keepSignedOutSession() async {
    await sessions.save(_session);
    await phrases.save(_phrase);
    await sessions.setSignedOut(true);
  }

  group('phraseMatches', () {
    test('accepts the phrase stored on this device', () async {
      await phrases.save(_phrase);

      expect(await matcher.phraseMatches(_phrase), isTrue);
    });

    test('ignores casing and extra whitespace', () async {
      await phrases.save(_phrase);

      expect(
        await matcher.phraseMatches('  ALPHA bravo   charlie delta echo '
            'foxtrot golf hotel india juliet kilo Lima \n'),
        isTrue,
      );
    });

    test('rejects a different phrase', () async {
      await phrases.save(_phrase);

      expect(await matcher.phraseMatches('$_phrase mike'), isFalse);
    });

    test('rejects any phrase when none is stored', () async {
      expect(await matcher.phraseMatches(_phrase), isFalse);
    });
  });

  group('hasStoredPhrase', () {
    test('is true once a phrase is stored', () async {
      await phrases.save(_phrase);

      expect(await matcher.hasStoredPhrase(), isTrue);
    });

    test('is false when no phrase is stored', () async {
      expect(await matcher.hasStoredPhrase(), isFalse);
    });
  });

  group('matchesKeptSession', () {
    test('matches the signed-out account with its phrase', () async {
      await keepSignedOutSession();

      expect(
        await matcher.matchesKeptSession(username: 'alice', phrase: _phrase),
        isTrue,
      );
    });

    test('matches the username regardless of a leading @ or casing', () async {
      await keepSignedOutSession();

      expect(
        await matcher.matchesKeptSession(username: '@Alice', phrase: _phrase),
        isTrue,
      );
    });

    test('does not match a different username', () async {
      await keepSignedOutSession();

      expect(
        await matcher.matchesKeptSession(username: 'bob', phrase: _phrase),
        isFalse,
      );
    });

    test('does not match a wrong phrase', () async {
      await keepSignedOutSession();

      expect(
        await matcher.matchesKeptSession(
            username: 'alice', phrase: '$_phrase mike'),
        isFalse,
      );
    });

    test('does not match when the user never signed out', () async {
      // A session without the manual sign-out gate is a server-forced
      // sign-out (revoked device) — resuming it would just be rejected again.
      await sessions.save(_session);
      await phrases.save(_phrase);

      expect(
        await matcher.matchesKeptSession(username: 'alice', phrase: _phrase),
        isFalse,
      );
    });

    test('does not match when no session is kept', () async {
      await phrases.save(_phrase);

      expect(
        await matcher.matchesKeptSession(username: 'alice', phrase: _phrase),
        isFalse,
      );
    });
  });
}
