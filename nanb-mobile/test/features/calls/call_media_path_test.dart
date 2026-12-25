import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:nanb_chat/features/calls/call_stats_parser.dart';
import 'package:nanb_chat/features/calls/call_stats_sampler.dart';
import 'package:nanb_chat/features/calls/models/call_quality_sample.dart';
import 'package:nanb_chat/features/calls/models/call_signal.dart';
import 'package:nanb_chat/features/calls/turn_credentials_loader.dart';

StatsReport _r(String id, String type, Map<String, dynamic> v) =>
    StatsReport(id, type, 0, {'id': id, ...v});

List<StatsReport> _reports({String relayProtocol = 'tls'}) => [
      _r('T', 'transport', {'selectedCandidatePairId': 'P'}),
      _r('P', 'candidate-pair', {
        'localCandidateId': 'L',
        'remoteCandidateId': 'R',
        'currentRoundTripTime': 0.25,
      }),
      _r('L', 'local-candidate', {
        'candidateType': 'relay',
        'protocol': 'udp',
        'relayProtocol': relayProtocol,
        'ip': '203.0.113.9',
      }),
      _r('R', 'remote-candidate', {'candidateType': 'relay', 'protocol': 'udp'}),
      _r('I', 'inbound-rtp', {
        'kind': 'audio',
        'jitter': 0.02,
        'jitterBufferDelay': 40.0,
        'jitterBufferEmittedCount': 100,
        'packetsLost': 7,
        'concealedSamples': 50,
        'totalSamplesReceived': 1000,
      }),
    ];

void main() {
  group('TURN url ordering', () {
    const server = [
      'turns:turn.nanb.link:443?transport=tcp',
      'turn:turn.nanb.link:3478?transport=udp',
      'turn:turn.nanb.link:3478?transport=tcp',
    ];

    test('puts the UDP relay first', () {
      expect(orderTurnUrls(server).first,
          'turn:turn.nanb.link:3478?transport=udp');
    });

    test('puts the TLS relay last as the final fallback', () {
      expect(orderTurnUrls(server).last,
          'turns:turn.nanb.link:443?transport=tcp');
    });

    test('keeps every url', () {
      expect(orderTurnUrls(server), hasLength(3));
    });
  });

  group('call stats parser', () {
    test('reads the selected pair candidate types', () {
      final s = parseCallStats(_reports());
      expect(s.localCandidateType, 'relay');
    });

    test('reads the relay protocol', () {
      expect(parseCallStats(_reports()).relayProtocol, 'tls');
    });

    test('converts round trip time to milliseconds', () {
      expect(parseCallStats(_reports()).roundTripTimeMs, 250);
    });

    test('computes the average jitter buffer delay in milliseconds', () {
      expect(parseCallStats(_reports()).avgJitterBufferDelayMs, 400);
    });

    test('computes the concealed sample ratio', () {
      expect(parseCallStats(_reports()).concealedRatio, 0.05);
    });

    test('reads packets lost', () {
      expect(parseCallStats(_reports()).packetsLost, 7);
    });

    test('flags a TLS relay as a TCP path', () {
      expect(parseCallStats(_reports()).isTcpPath, isTrue);
    });

    test('does not flag a UDP relay as a TCP path', () {
      expect(parseCallStats(_reports(relayProtocol: 'udp')).isTcpPath, isFalse);
    });

    test('tolerates string numbers', () {
      final s = parseCallStats([
        _r('I', 'inbound-rtp', {'mediaType': 'audio', 'jitter': '0.01'}),
      ]);
      expect(s.jitterMs, 10);
    });

    test('an empty report yields an all-unknown sample', () {
      expect(parseCallStats(const []).localCandidateType, isNull);
    });

    test('the log line never contains an address', () {
      expect(parseCallStats(_reports()).toLogLine(), isNot(contains('203.')));
    });
  });

  group('call stats sampler', () {
    test('delivers a sample after the first delay', () async {
      final got = <CallQualitySample>[];
      final sampler = CallStatsSampler(
        fetch: () async => _reports(),
        onSample: got.add,
        firstDelay: const Duration(milliseconds: 10),
        interval: const Duration(milliseconds: 10),
      )..start();
      await Future<void>.delayed(const Duration(milliseconds: 35));
      sampler.stop();

      expect(got, isNotEmpty);
    });

    test('keeps sampling on an interval', () async {
      var count = 0;
      final sampler = CallStatsSampler(
        fetch: () async => _reports(),
        onSample: (_) => count++,
        firstDelay: const Duration(milliseconds: 5),
        interval: const Duration(milliseconds: 10),
      )..start();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      sampler.stop();

      expect(count, greaterThan(2));
    });

    test('stops sampling after stop()', () async {
      var count = 0;
      final sampler = CallStatsSampler(
        fetch: () async => _reports(),
        onSample: (_) => count++,
        firstDelay: const Duration(milliseconds: 5),
        interval: const Duration(milliseconds: 5),
      )..start();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      sampler.stop();
      final atStop = count;
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(count, atStop);
    });

    test('a failing fetch never throws and sampling continues', () async {
      var attempts = 0;
      var delivered = 0;
      final sampler = CallStatsSampler(
        fetch: () async {
          attempts++;
          if (attempts == 1) throw StateError('stats unavailable');
          return _reports();
        },
        onSample: (_) => delivered++,
        firstDelay: const Duration(milliseconds: 5),
        interval: const Duration(milliseconds: 10),
      )..start();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      sampler.stop();

      expect(delivered, greaterThan(0));
    });
  });

  group('invite send time on the wire', () {
    test('round-trips', () {
      final sig = CallSignal.invite(
        callId: 'c',
        mediaKind: CallMediaKind.audio,
        fromDeviceId: 'd',
        sentAtMs: 1234,
      );
      expect(CallSignal.tryDecode(sig.encode())!.sentAtMs, 1234);
    });

    test('is absent when an older build omits it', () {
      final sig = CallSignal.invite(
        callId: 'c',
        mediaKind: CallMediaKind.audio,
        fromDeviceId: 'd',
      );
      expect(CallSignal.tryDecode(sig.encode())!.sentAtMs, isNull);
    });
  });

  group('call stats: sending side and recent buffer', () {
    List<StatsReport> withExtras({double delay = 40.0, num emitted = 100}) => [
          ..._reports(),
          _r('O', 'outbound-rtp', {'kind': 'audio', 'packetsSent': 900}),
          _r('RI', 'remote-inbound-rtp',
              {'kind': 'audio', 'fractionLost': 0.18}),
          _r('I2', 'inbound-rtp', {
            'kind': 'audio',
            'packetsReceived': 1200,
            'packetsDiscarded': 3,
            'jitterBufferDelay': delay,
            'jitterBufferEmittedCount': emitted,
          }),
        ];

    test('the peer-reported loss of our outbound audio is parsed', () {
      expect(parseCallStats(withExtras()).peerFractionLost, 0.18);
    });

    test('packets sent are parsed from the outbound stream', () {
      expect(parseCallStats(withExtras()).packetsSent, 900);
    });

    test('packets received are parsed from the inbound stream', () {
      expect(parseCallStats(withExtras()).packetsReceived, 1200);
    });

    test('packets discarded are parsed from the inbound stream', () {
      expect(parseCallStats(withExtras()).packetsDiscarded, 3);
    });

    test('the network type of the local candidate is parsed', () {
      final reports = _reports()
        ..removeWhere((r) => r.id == 'L')
        ..add(_r('L', 'local-candidate',
            {'candidateType': 'relay', 'protocol': 'udp', 'networkType': 'wifi'}));
      expect(parseCallStats(reports).networkType, 'wifi');
    });

    test('the recent buffer delay is the change since the previous sample', () {
      final first = parseCallStats(withExtras(delay: 40, emitted: 100));
      final second = parseCallStats(withExtras(delay: 60, emitted: 200));

      expect(second.withRecentFrom(first).recentJitterBufferDelayMs,
          closeTo(200.0, 0.001));
    });

    test('there is no recent buffer delay without a previous sample', () {
      final first = parseCallStats(withExtras());

      expect(first.withRecentFrom(null).recentJitterBufferDelayMs, isNull);
    });

    test('the log line carries the peer-reported loss', () {
      expect(parseCallStats(withExtras()).toLogLine(), contains('peerlost=0.180'));
    });
  });
}
