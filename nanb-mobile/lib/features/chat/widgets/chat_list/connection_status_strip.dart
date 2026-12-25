import 'package:flutter/material.dart';

import '../../../../app/design_tokens.dart';
import '../../../../core/network/connection_state.dart' as conn;

/// The quiet line under the filters reporting the connection and Tor path.
class ConnectionStatusStrip extends StatelessWidget {
  const ConnectionStatusStrip({
    super.key,
    required this.state,
    this.onion = false,
    this.torSelected = false,
  });

  final conn.ConnectionState state;

  /// Tor is the chosen transport, bootstrapped or not: the connecting label
  /// says so.
  final bool torSelected;

  /// Traffic is genuinely flowing over the Tor onion service.
  final bool onion;

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    final connected = state == conn.ConnectionState.connected;
    final label = switch (state) {
      conn.ConnectionState.connected => 'Connected · E2EE',
      conn.ConnectionState.connecting =>
        torSelected ? 'Connecting via Tor…' : 'Connecting…',
      conn.ConnectionState.reconnecting =>
        torSelected ? 'Reconnecting via Tor…' : 'Reconnecting…',
      conn.ConnectionState.signedOut => 'Signed out',
    };
    final faint = TextStyle(fontSize: 11, color: t.textFaint);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: connected ? t.accent : t.warn,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(label, style: faint)),
          if (onion) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: t.accentContainer,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'ONION',
                style: TextStyle(fontSize: 10, color: t.accentContainerText),
              ),
            ),
            const SizedBox(width: 8),
          ],
          Text('v1 · nanb.link', style: faint),
        ],
      ),
    );
  }
}
