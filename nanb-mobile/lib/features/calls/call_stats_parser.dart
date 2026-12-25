import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'models/call_quality_sample.dart';

/// Turns a raw `getStats()` report list into a [CallQualitySample]. Pure and
/// tolerant: platforms report numbers as num OR string and omit fields freely,
/// so every lookup is best-effort and a missing figure stays null.
CallQualitySample parseCallStats(List<StatsReport> reports) {
  final byId = <String, StatsReport>{for (final r in reports) r.id: r};

  StatsReport? pair;
  for (final r in reports) {
    if (r.type == 'transport') {
      final id = r.values['selectedCandidatePairId']?.toString();
      if (id != null && byId[id] != null) pair = byId[id];
    }
  }
  pair ??= reports.cast<StatsReport?>().firstWhere(
        (r) =>
            r!.type == 'candidate-pair' &&
            (_bool(r.values['selected']) ||
                (_bool(r.values['nominated']) &&
                    r.values['state']?.toString() == 'succeeded')),
        orElse: () => null,
      );

  final local = byId[pair?.values['localCandidateId']?.toString()];
  final remote = byId[pair?.values['remoteCandidateId']?.toString()];

  StatsReport? inbound;
  for (final r in reports) {
    if (r.type != 'inbound-rtp') continue;
    final kind = (r.values['kind'] ?? r.values['mediaType'])?.toString();
    if (kind == 'audio') inbound = r;
  }

  StatsReport? outbound;
  StatsReport? remoteInbound;
  for (final r in reports) {
    final kind = (r.values['kind'] ?? r.values['mediaType'])?.toString();
    if (kind != 'audio') continue;
    if (r.type == 'outbound-rtp') outbound = r;
    if (r.type == 'remote-inbound-rtp') remoteInbound = r;
  }

  final rtt = _num(pair?.values['currentRoundTripTime']);
  final jitter = _num(inbound?.values['jitter']);
  final delay = _num(inbound?.values['jitterBufferDelay']);
  final emitted = _num(inbound?.values['jitterBufferEmittedCount']);
  final concealed = _num(inbound?.values['concealedSamples']);
  final total = _num(inbound?.values['totalSamplesReceived']);
  final lost = _num(inbound?.values['packetsLost']);

  return CallQualitySample(
    localCandidateType: local?.values['candidateType']?.toString(),
    remoteCandidateType: remote?.values['candidateType']?.toString(),
    localProtocol: local?.values['protocol']?.toString().toLowerCase(),
    relayProtocol: local?.values['relayProtocol']?.toString().toLowerCase(),
    roundTripTimeMs: rtt == null ? null : rtt * 1000,
    jitterMs: jitter == null ? null : jitter * 1000,
    avgJitterBufferDelayMs: (delay != null && emitted != null && emitted > 0)
        ? delay / emitted * 1000
        : null,
    packetsLost: lost?.round(),
    concealedRatio:
        (concealed != null && total != null && total > 0) ? concealed / total : null,
    packetsReceived: _num(inbound?.values['packetsReceived'])?.round(),
    packetsDiscarded: _num(inbound?.values['packetsDiscarded'])?.round(),
    packetsSent: _num(outbound?.values['packetsSent'])?.round(),
    peerFractionLost: _num(remoteInbound?.values['fractionLost']),
    networkType: local?.values['networkType']?.toString().toLowerCase(),
    jitterBufferDelaySeconds: delay,
    jitterBufferEmittedCount: emitted,
  );
}

double? _num(Object? v) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v);
  return null;
}

bool _bool(Object? v) => v == true || v?.toString() == 'true';
