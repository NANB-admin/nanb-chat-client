import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/models/envelope.dart';
import 'package:nanb_chat/features/chat/services/sealed_inner_type_policy.dart';

void main() {
  test('nested sealed is not an allowed inner type', () {
    expect(SealedInnerTypePolicy.isAllowedInner(EnvelopeType.sealed), isFalse);
  });

  test('server-originated delivery_status is not allowed inside a seal', () {
    expect(SealedInnerTypePolicy.isAllowedInner(EnvelopeType.deliveryStatus),
        isFalse);
  });

  test('devices_changed is not allowed inside a seal', () {
    expect(SealedInnerTypePolicy.isAllowedInner(EnvelopeType.devicesChanged),
        isFalse);
  });

  test('typing is not allowed inside a seal', () {
    expect(SealedInnerTypePolicy.isAllowedInner(EnvelopeType.typing), isFalse);
  });

  test('an unknown type is not allowed inside a seal', () {
    expect(SealedInnerTypePolicy.isAllowedInner('self_sync_evil'), isFalse);
  });

  for (final type in [
    EnvelopeType.mlsWelcome,
    EnvelopeType.mlsApplication,
    EnvelopeType.mlsHandshake,
    EnvelopeType.textLegacy,
    EnvelopeType.deliveredReceipt,
    EnvelopeType.groupRecovery,
  ]) {
    test('$type remains allowed inside a seal', () {
      expect(SealedInnerTypePolicy.isAllowedInner(type), isTrue);
    });
  }

  test('a delivered receipt is refused when it arrives without a seal', () {
    expect(
        SealedInnerTypePolicy.isRefusedOutsideSeal(
            EnvelopeType.deliveredReceipt),
        isTrue);
  });

  test('group recovery stays accepted without a seal (unsealed fallback)', () {
    expect(
        SealedInnerTypePolicy.isRefusedOutsideSeal(EnvelopeType.groupRecovery),
        isFalse);
  });
}
