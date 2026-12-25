import '../../../core/models/device.dart';
import 'conversation.dart';

/// One conversation the own-device sweep will add [devices] to.
class PendingOwnDeviceAdd {
  const PendingOwnDeviceAdd({required this.conversation, required this.devices});

  final Conversation conversation;

  /// This account's devices missing from [conversation]'s group.
  final List<Device> devices;
}
