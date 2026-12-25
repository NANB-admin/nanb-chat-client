import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/chat/widgets/avatar_image.dart';
import '../providers.dart';

final _ownUsernameProvider = FutureProvider.autoDispose<String?>(
  (ref) async => (await ref.watch(sessionRepositoryProvider).current())
      ?.username,
);

/// The signed-in user's small avatar on the Profile destination.
class ProfileNavAvatar extends ConsumerWidget {
  const ProfileNavAvatar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(myDisplayNameProvider).valueOrNull ??
        ref.watch(_ownUsernameProvider).valueOrNull ??
        '';
    return AvatarImage(
      name: name,
      descriptor: ref.watch(myAvatarProvider).valueOrNull,
      size: 24,
    );
  }
}
