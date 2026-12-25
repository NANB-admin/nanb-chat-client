/// The slices of per-envelope receive cost that catch-up reports separately,
/// so an optimisation targets the phase that actually dominates.
enum ReceivePhase {
  /// Opening the sealed-sender outer layer (pure-Dart X25519 + AES-GCM).
  unseal,

  /// The inner decrypt (native CoreCrypto round trip, or the Dart ratchet).
  decrypt,

  /// Writing the message + conversation row to SQLCipher.
  persist,
}
