import '../models/chat_message.dart';

/// Opens a playable stream over a chunked video, or null when [m] isn't one.
/// The caller must close it.
typedef VideoStreamOpener
    = Future<({Uri url, Future<void> Function() close})?> Function(
        ChatMessage m);
