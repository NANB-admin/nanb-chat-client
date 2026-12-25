import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/app/providers.dart';
import 'package:nanb_chat/core/auth/app_lock_service.dart';
import 'package:nanb_chat/core/secure_storage/secure_storage.dart';
import 'package:nanb_chat/features/onboarding/recovery_phrase_storage.dart';
import 'package:nanb_chat/features/onboarding/resume_auth_screen.dart';

const _phrase =
    'boy wink flock dizzy inject enforce mercy offer wasp oil settle peasant';

/// A device that HAS a screen lock, so without phrase-only mode the screen
/// would pick the biometric/device-PIN factor instead of the phrase.
class _LockedDevice implements AppLockService {
  @override
  Future<bool> canAuthenticate() async => true;

  @override
  Future<bool> authenticate({required String reason}) async => false;
}

/// Pushes the phrase-only resume screen and records what it pops with.
class _Host extends StatefulWidget {
  const _Host();

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  bool? result;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Column(
          children: [
            TextButton(
              onPressed: () async {
                final r = await Navigator.of(context).push<bool>(
                  MaterialPageRoute(
                    builder: (_) => const ResumeAuthScreen(
                      handle: '@alice',
                      phraseOnly: true,
                    ),
                  ),
                );
                setState(() => result = r);
              },
              child: const Text('open'),
            ),
            Text('result: $result'),
          ],
        ),
      );
}

Future<void> _open(WidgetTester tester, {String? storedPhrase}) async {
  final storage = SecureStorageInMemory();
  if (storedPhrase != null) {
    await RecoveryPhraseStorage(storage).save(storedPhrase);
  }
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        secureStorageProvider.overrideWithValue(storage),
        appLockServiceProvider.overrideWithValue(_LockedDevice()),
      ],
      child: const MaterialApp(home: _Host()),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('asks for the recovery phrase even on a device with a lock',
      (tester) async {
    await _open(tester, storedPhrase: _phrase);

    expect(find.text('Enter your recovery phrase'), findsOneWidget);
  });

  testWidgets('the correct phrase signs in', (tester) async {
    await _open(tester, storedPhrase: _phrase);

    await tester.enterText(find.byType(TextField), 'Boy wink flock dizzy '
        'inject enforce mercy offer wasp oil settle peasant');
    await tester.tap(find.text('SIGN IN'));
    await tester.pumpAndSettle();

    expect(find.text('result: true'), findsOneWidget);
  });

  testWidgets('a wrong phrase is rejected and keeps the screen open',
      (tester) async {
    await _open(tester, storedPhrase: _phrase);

    await tester.enterText(find.byType(TextField), '$_phrase extra');
    await tester.tap(find.text('SIGN IN'));
    await tester.pumpAndSettle();

    expect(find.text("That doesn't match this account's recovery phrase."),
        findsOneWidget);
  });

  testWidgets('explains when no phrase is saved on the device',
      (tester) async {
    await _open(tester);

    expect(find.text('No recovery phrase on this device'), findsOneWidget);
  });
}
