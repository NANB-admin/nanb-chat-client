import 'conversation.dart';

/// Applies what was decided about a peer to a newly created 1:1.
typedef RestoreContact = Conversation Function(
  Conversation convo,
  String peerAccountId, {
  bool userInitiated,
});
