/// One sendable sticker: either bundled with the app (a Flutter asset) or made
/// by the user (kept in the app's private sticker storage under a
/// content-derived file name). Equality is by [id], so two handles to the same
/// sticker compare equal and work as widget keys.
class Sticker {
  const Sticker.asset(String path)
      : assetPath = path,
        userName = null;

  const Sticker.user(String name)
      : userName = name,
        assetPath = null;

  /// Set for a bundled sticker, null otherwise.
  final String? assetPath;

  /// Set for a user-made sticker, null otherwise: its name in sticker storage,
  /// the same on every device that holds it.
  final String? userName;

  bool get isUserMade => userName != null;

  /// Stable identity: the asset path or the storage name.
  String get id => assetPath ?? userName!;

  String get mimeType => mimeTypeFor(id);

  /// MIME type inferred from the file extension, which is how the sender tells
  /// the recipient how to decode the bytes. Unknown extensions fall back to PNG
  /// (the format every bundled sticker uses).
  static String mimeTypeFor(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.gif')) return 'image/gif';
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    return 'image/png';
  }

  @override
  bool operator ==(Object other) => other is Sticker && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
