import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/design_tokens.dart';
import '../../../app/providers.dart';
import '../../../app/widgets/app_sheet.dart';
import '../../../app/widgets/sheet_primary_button.dart';
import '../../../core/platform/ephemeral_clipboard.dart';
import '../safety_number.dart';
import 'safety_number_code.dart';

/// Opens the "Verify identity" sheet for a 1:1 conversation.
Future<void> showVerifyIdentitySheet(
  BuildContext context,
  String conversationId,
) =>
    showAppSheet<void>(
      context,
      builder: (_) => VerifyIdentitySheet(conversationId: conversationId),
    );

/// The safety number derived from the local and peer identity keys, with Copy
/// and Mark as verified.
class VerifyIdentitySheet extends ConsumerStatefulWidget {
  const VerifyIdentitySheet({super.key, required this.conversationId});

  final String conversationId;

  @override
  ConsumerState<VerifyIdentitySheet> createState() =>
      _VerifyIdentitySheetState();
}

class _VerifyIdentitySheetState extends ConsumerState<VerifyIdentitySheet> {
  /// Null while loading; empty when a key is not available yet.
  String? _number;
  List<int>? _peerKey;

  Future<void> _compute(List<int> peerKey) async {
    final mine = await ref.read(cryptoBridgeProvider).currentIdentity();
    final number = await SafetyNumber.compute(
      mineKey: mine?.publicKey ?? const <int>[],
      peerKey: peerKey,
    );
    if (mounted) setState(() => _number = number);
  }

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    final notifier = ref.watch(conversationsProvider);
    final convo = notifier.byId(widget.conversationId);
    // The peer's key can arrive (or change) while the sheet is open.
    final key = convo?.peerIdentityPubKey;
    if (key != null && !listEquals(key, _peerKey)) {
      _peerKey = key;
      unawaited(_compute(key));
    }
    final number = _number;
    final hasNumber = number != null && number.isNotEmpty;
    final verified = convo?.verified ?? false;
    final name = convo?.peerUsername ?? 'this contact';
    final body = TextStyle(fontSize: 14, height: 1.5, color: t.textMuted);
    return AppSheet(
      title: 'Verify identity',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            verified
                ? 'You marked $name as verified on this device.'
                : 'Compare your security code with $name through a trusted '
                    "channel. Their identity isn't marked verified.",
            style: body,
          ),
          const SizedBox(height: 12),
          if (number != null && number.isEmpty)
            Text(
              "Not available yet \u2014 this contact's encryption key hasn't "
              "been retrieved. It appears once you've exchanged a message with "
              'them.',
              style: body,
            )
          else
            SafetyNumberCode(number: number),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: hasNumber ? () => copyEphemeral(number) : null,
            icon: const Icon(Icons.copy_outlined, size: 16),
            label: const Text('Copy'),
            style: OutlinedButton.styleFrom(
              foregroundColor: t.text,
              side: BorderSide(color: t.borderStrong),
              minimumSize: const Size.fromHeight(48),
              shape: const StadiumBorder(),
            ),
          ),
          if (hasNumber && !verified) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () =>
                  notifier.setVerified(widget.conversationId, true),
              icon: const Icon(Icons.check, size: 16),
              label: const Text('Mark as verified'),
              style: OutlinedButton.styleFrom(
                foregroundColor: t.accent,
                side: BorderSide(color: t.accent),
                minimumSize: const Size.fromHeight(48),
                shape: const StadiumBorder(),
              ),
            ),
          ],
          const SizedBox(height: 8),
          SheetPrimaryButton(
            label: 'Done',
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }
}
