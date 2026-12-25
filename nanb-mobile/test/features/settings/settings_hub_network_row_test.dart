import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:nanb_chat/app/providers.dart';
import 'package:nanb_chat/app/theme.dart';
import 'package:nanb_chat/core/network/connection_state.dart' as conn;
import 'package:nanb_chat/features/chat/conversations_notifier.dart';
import 'package:nanb_chat/features/settings/app_preferences_notifier.dart';
import 'package:nanb_chat/features/settings/app_preferences_repository.dart';
import 'package:nanb_chat/features/settings/models/app_preferences.dart';
import 'package:nanb_chat/features/settings/settings_hub_screen.dart';

class _MockConversations extends Mock implements ConversationsNotifier {}

class _MockRepository extends Mock implements AppPreferencesRepository {}

void main() {
  Future<void> pumpHub(WidgetTester tester, {required bool torOn}) async {
    // Tall enough that the whole settings list is built.
    tester.view.physicalSize = const Size(1080, 4000);
    addTearDown(tester.view.resetPhysicalSize);
    final conversations = _MockConversations();
    when(() => conversations.conversations).thenReturn([]);
    when(() => conversations.connectionState)
        .thenReturn(conn.ConnectionState.connected);
    final preferences = AppPreferencesNotifier(_MockRepository())
      ..hydrateFrom(AppPreferences(builtInTorEnabled: torOn));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          conversationsProvider.overrideWith((_) => conversations),
          appPreferencesProvider.overrideWith((_) => preferences),
        ],
        child: MaterialApp(
          theme: buildLightTheme(),
          home: const SettingsHubScreen(),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('the Network row says Tor is in use when it is on',
      (tester) async {
    await pumpHub(tester, torOn: true);

    expect(find.text('connected · via Tor'), findsOneWidget);
  });

  testWidgets('the Network row says Tor is off when it is', (tester) async {
    await pumpHub(tester, torOn: false);

    expect(find.text('connected · built-in Tor off'), findsOneWidget);
  });
}
