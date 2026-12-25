/// A chat that lost a message on this device and still has history to ask for.
class OwedHistoryRequest {
  const OwedHistoryRequest({this.sends = 0, this.lastSentMs = 0});

  /// Requests that went out so far.
  final int sends;
  final int lastSentMs;

  Map<String, Object?> toJson() => {'n': sends, 't': lastSentMs};

  factory OwedHistoryRequest.fromJson(Map<String, Object?> json) =>
      OwedHistoryRequest(
        sends: json['n'] as int,
        lastSentMs: json['t'] as int,
      );
}
