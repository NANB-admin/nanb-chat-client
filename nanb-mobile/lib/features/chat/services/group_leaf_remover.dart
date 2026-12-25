import '../../../core/crypto/crypto_bridge.dart';
import '../../../core/models/envelope.dart' as wire;
import '../../../core/network/api_client.dart';
import 'fanout_leg_retry.dart';

/// Removes device leaves from a group's MLS tree and sends each Commit on. A
/// copy that cannot be sent is kept and retried: the Commit is already applied
/// here, so giving up would leave that device behind for good.
class GroupLeafRemover {
  GroupLeafRemover({required CryptoBridge crypto, required FanoutLegRetry outbox})
      : _crypto = crypto,
        _outbox = outbox;

  final CryptoBridge _crypto;
  final FanoutLegRetry _outbox;

  /// [deviceIds] must not include this device's own. The caller holds the
  /// conversation's lock. [recipients] are (account id, device id) pairs.
  Future<void> remove({
    required String conversationId,
    required Iterable<String> deviceIds,
    required List<(String, String)> recipients,
  }) async {
    for (final deviceId in deviceIds) {
      final List<int> commit;
      try {
        commit = await _crypto.removeMember(
            groupId: conversationId, targetDeviceId: deviceId);
      } catch (e) {
        // Already gone from our MLS group; nothing left to commit.
        if (e.toString().contains('keyPackage references')) continue;
        rethrow;
      }
      await _outbox.sendHeld(await _outbox.holdAll([
        for (final (accountId, recipient) in recipients)
          SubmitMessagePayload(
            conversationId: conversationId,
            envelopeType: wire.EnvelopeType.mlsHandshake,
            recipientAccountId: accountId,
            recipientDeviceId: recipient,
            ciphertext: commit,
          ),
      ]));
    }
  }
}
