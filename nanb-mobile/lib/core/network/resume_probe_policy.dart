import '../models/resume_probe_plan.dart';

/// Decides how the app-resume path should verify the WebSocket.
///
/// After a long background the radio has slept / the NAT has dropped the idle
/// connection, so the socket is almost certainly dead and probing it only
/// burns the probe timeout before the reconnect that was always coming. After a
/// short background the socket usually survived, so a quick probe keeps it
/// (avoiding a multi-second reconnect over Tor) — but capped tightly so a dead
/// socket is noticed fast.
class ResumeProbePolicy {
  const ResumeProbePolicy._();

  /// A background at least this long skips the probe entirely.
  static const Duration skipProbeAfter = Duration(minutes: 2);

  /// Upper bound on how long a probe may wait for a pong.
  static const Duration probeTimeout = Duration(seconds: 2);

  /// [backgroundedFor] is null when unknown (treated as a short background).
  ///
  /// [skipAllowed] is false when an unconfirmed socket triggers an expensive
  /// transport recovery (built-in Tor: a full re-bootstrap). There the probe is
  /// what tells a surviving connection apart from a wedged one, so it always
  /// runs, capped at [probeTimeout].
  static ResumeProbePlan planFor(Duration? backgroundedFor,
      {bool skipAllowed = true}) {
    if (skipAllowed &&
        backgroundedFor != null &&
        backgroundedFor >= skipProbeAfter) {
      return const ResumeProbePlan.skipProbe();
    }
    return const ResumeProbePlan.probe(probeTimeout);
  }
}
