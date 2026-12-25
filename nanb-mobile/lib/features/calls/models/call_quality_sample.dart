import 'package:flutter/foundation.dart';

/// One privacy-safe snapshot of a live call's media path quality. Carries only
/// candidate TYPES and PROTOCOLS (never addresses) plus numeric health figures,
/// so it can be written to the content-free diagnostics trail.
@immutable
class CallQualitySample {
  const CallQualitySample({
    this.localCandidateType,
    this.remoteCandidateType,
    this.localProtocol,
    this.relayProtocol,
    this.roundTripTimeMs,
    this.jitterMs,
    this.avgJitterBufferDelayMs,
    this.packetsLost,
    this.concealedRatio,
    this.packetsReceived,
    this.packetsDiscarded,
    this.packetsSent,
    this.peerFractionLost,
    this.networkType,
    this.jitterBufferDelaySeconds,
    this.jitterBufferEmittedCount,
    this.recentJitterBufferDelayMs,
  });

  /// `relay` / `host` / `srflx` / `prflx`.
  final String? localCandidateType;
  final String? remoteCandidateType;

  /// Candidate protocol (`udp` / `tcp`).
  final String? localProtocol;

  /// For a relay candidate: the client-to-TURN protocol (`udp` / `tcp` / `tls`),
  /// when the platform reports it.
  final String? relayProtocol;

  final double? roundTripTimeMs;
  final double? jitterMs;

  /// jitterBufferDelay / jitterBufferEmittedCount, in ms.
  final double? avgJitterBufferDelayMs;
  final int? packetsLost;

  /// concealedSamples / totalSamplesReceived (0..1).
  final double? concealedRatio;

  /// Inbound audio packets received / dropped by the jitter buffer.
  final int? packetsReceived;
  final int? packetsDiscarded;

  /// Outbound audio packets sent, and the share (0..1) of them the PEER reports
  /// losing (its RTCP receiver report). Loss seen here but not in
  /// [packetsLost] means the loss is on OUR sending path.
  final int? packetsSent;
  final double? peerFractionLost;

  /// Local interface type the call rides on (wifi / cellular / ethernet).
  final String? networkType;

  /// Raw cumulative jitter-buffer figures, kept so the sampler can compute the
  /// buffer delay over the LAST interval ([recentJitterBufferDelayMs]). The
  /// cumulative average in [avgJitterBufferDelayMs] lags a delay that grows.
  final double? jitterBufferDelaySeconds;
  final double? jitterBufferEmittedCount;
  final double? recentJitterBufferDelayMs;

  /// This sample with [recentJitterBufferDelayMs] filled in from [previous].
  CallQualitySample withRecentFrom(CallQualitySample? previous) {
    final d = jitterBufferDelaySeconds;
    final e = jitterBufferEmittedCount;
    final pd = previous?.jitterBufferDelaySeconds;
    final pe = previous?.jitterBufferEmittedCount;
    double? recent;
    if (d != null && e != null && pd != null && pe != null && e > pe) {
      recent = (d - pd) / (e - pe) * 1000;
    }
    return CallQualitySample(
      localCandidateType: localCandidateType,
      remoteCandidateType: remoteCandidateType,
      localProtocol: localProtocol,
      relayProtocol: relayProtocol,
      roundTripTimeMs: roundTripTimeMs,
      jitterMs: jitterMs,
      avgJitterBufferDelayMs: avgJitterBufferDelayMs,
      packetsLost: packetsLost,
      concealedRatio: concealedRatio,
      packetsReceived: packetsReceived,
      packetsDiscarded: packetsDiscarded,
      packetsSent: packetsSent,
      peerFractionLost: peerFractionLost,
      networkType: networkType,
      jitterBufferDelaySeconds: d,
      jitterBufferEmittedCount: e,
      recentJitterBufferDelayMs: recent,
    );
  }

  /// True when media is carried over a TCP/TLS leg (head-of-line blocking risk).
  bool get isTcpPath =>
      localProtocol == 'tcp' || relayProtocol == 'tcp' || relayProtocol == 'tls';

  /// One log line; unknown figures print as `-`.
  String toLogLine() {
    String f(double? v) => v == null ? '-' : v.toStringAsFixed(1);
    return 'call stats pair=${localCandidateType ?? '-'}/'
        '${remoteCandidateType ?? '-'} proto=${localProtocol ?? '-'} '
        'relay=${relayProtocol ?? '-'} rtt=${f(roundTripTimeMs)}ms '
        'jitter=${f(jitterMs)}ms jbuf=${f(avgJitterBufferDelayMs)}ms '
        'jbufnow=${f(recentJitterBufferDelayMs)}ms '
        'lost=${packetsLost ?? '-'} rx=${packetsReceived ?? '-'} '
        'disc=${packetsDiscarded ?? '-'} sent=${packetsSent ?? '-'} '
        'peerlost=${peerFractionLost == null ? '-' : peerFractionLost!.toStringAsFixed(3)} '
        'net=${networkType ?? '-'} '
        'concealed=${concealedRatio == null ? '-' : concealedRatio!.toStringAsFixed(3)}';
  }
}
