import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import 'services/recent_emoji_store.dart';

/// Recently used emoji, kept in this device's secure storage (web too).
final recentEmojiStoreProvider = Provider<RecentEmojiStore>(
  (ref) => RecentEmojiStore(storage: ref.watch(secureStorageProvider)),
);
