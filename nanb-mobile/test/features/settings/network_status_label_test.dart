import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/network/connection_state.dart' as conn;
import 'package:nanb_chat/features/settings/network_status_label.dart';

void main() {
  String label(
    conn.ConnectionState state, {
    bool torAvailable = true,
    bool torSelected = false,
  }) =>
      networkStatusLabel(
        state: state,
        torAvailable: torAvailable,
        torSelected: torSelected,
      );

  test('says the connection goes via Tor when Tor is on', () {
    expect(label(conn.ConnectionState.connected, torSelected: true),
        'connected · via Tor');
  });

  test('says built-in Tor is off when it is', () {
    expect(label(conn.ConnectionState.connected),
        'connected · built-in Tor off');
  });

  test('leaves Tor out where the app has none', () {
    expect(label(conn.ConnectionState.connected, torAvailable: false),
        'connected');
  });

  test('shows a connection still being made', () {
    expect(label(conn.ConnectionState.connecting, torSelected: true),
        'connecting · via Tor');
  });

  test('shows a lost connection being retried', () {
    expect(label(conn.ConnectionState.reconnecting, torAvailable: false),
        'reconnecting');
  });

  test('shows a signed-out session', () {
    expect(label(conn.ConnectionState.signedOut, torAvailable: false),
        'signed out');
  });
}
