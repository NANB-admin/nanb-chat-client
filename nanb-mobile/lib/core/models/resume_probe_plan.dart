/// How to verify the socket on app resume: probe it (bounded by [timeout]) or
/// skip straight to a reconnect.
class ResumeProbePlan {
  const ResumeProbePlan.probe(Duration this.timeout) : skip = false;
  const ResumeProbePlan.skipProbe()
      : skip = true,
        timeout = null;

  /// True when the socket should be treated as dead without probing.
  final bool skip;

  /// Max wait for a pong; null when [skip] is true.
  final Duration? timeout;
}
