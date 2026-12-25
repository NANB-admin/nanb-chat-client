import '../../core/network/connection_state.dart' as conn;

/// The one-line connection summary under Settings > Network.
///
/// [torAvailable] is false where the app has no built-in Tor (the browser), and
/// the line then says nothing about it. Off phrases it as "built-in Tor off"
/// because the app can't tell whether Orbot is carrying its traffic.
String networkStatusLabel({
  required conn.ConnectionState state,
  required bool torAvailable,
  required bool torSelected,
}) {
  final connection = switch (state) {
    conn.ConnectionState.connected => 'connected',
    conn.ConnectionState.connecting => 'connecting',
    conn.ConnectionState.reconnecting => 'reconnecting',
    conn.ConnectionState.signedOut => 'signed out',
  };
  if (!torAvailable) return connection;
  return '$connection · ${torSelected ? 'via Tor' : 'built-in Tor off'}';
}
