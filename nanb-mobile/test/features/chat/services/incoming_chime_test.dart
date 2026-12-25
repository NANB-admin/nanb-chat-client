import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/services/incoming_chime.dart';

void main() {
  group('AudioIncomingChime', () {
    late List<String> played;
    late DateTime clock;
    late AudioIncomingChime chime;

    setUp(() {
      played = [];
      clock = DateTime(2026, 1, 1);
      chime = AudioIncomingChime(
        playAsset: (path) async => played.add(path),
        now: () => clock,
      );
    });

    test('plays the bundled chime asset (not a data: URL the page CSP blocks)',
        () {
      chime.play();

      expect(played.single, chimeAsset);
      expect(played.single, isNot(startsWith('data:')));
    });

    test('a burst within the gap is one chime', () {
      chime.play();
      clock = clock.add(const Duration(milliseconds: 300));
      chime.play();

      expect(played, hasLength(1));
    });

    test('chimes again once the gap has passed', () {
      chime.play();
      clock = clock.add(const Duration(seconds: 2));
      chime.play();

      expect(played, hasLength(2));
    });

    test('a playback failure is swallowed', () {
      final failing = AudioIncomingChime(
        playAsset: (_) async => throw StateError('autoplay blocked'),
        now: () => clock,
      );

      expect(failing.play, returnsNormally);
    });
  });
}
