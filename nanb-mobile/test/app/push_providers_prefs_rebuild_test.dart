import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/app/providers.dart';
import 'package:nanb_chat/core/secure_storage/secure_storage.dart';
import 'package:nanb_chat/features/settings/app_preferences_notifier.dart';
import 'package:nanb_chat/features/settings/app_preferences_repository.dart';

Future<(ProviderContainer, AppPreferencesNotifier)> _container() async {
  final storage = SecureStorageInMemory();
  final prefs = AppPreferencesNotifier(AppPreferencesRepository(storage));
  await prefs.load();
  final container = ProviderContainer(
    overrides: [
      secureStorageProvider.overrideWithValue(storage),
      appPreferencesProvider.overrideWith((_) => prefs),
    ],
  );
  addTearDown(container.dispose);
  return (container, prefs);
}

void main() {
  test('an unrelated setting change keeps the same push token provider',
      () async {
    final (container, prefs) = await _container();
    final before = container.read(pushTokenProviderProvider);

    await prefs.setSendReadReceipts(false);

    expect(container.read(pushTokenProviderProvider), same(before));
  });

  test('an unrelated setting change keeps the same permission gate', () async {
    final (container, prefs) = await _container();
    final before = container.read(notificationPermissionGateProvider);

    await prefs.setSendReadReceipts(false);

    expect(container.read(notificationPermissionGateProvider), same(before));
  });

  test('an unrelated setting change keeps the same token registrar', () async {
    final (container, prefs) = await _container();
    final before = container.read(pushTokenRegistrarProvider);

    await prefs.setSendReadReceipts(false);

    expect(container.read(pushTokenRegistrarProvider), same(before));
  });
}
