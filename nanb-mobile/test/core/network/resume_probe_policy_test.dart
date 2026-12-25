import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/network/resume_probe_policy.dart';

void main() {
  test('a background of two minutes or more skips the probe', () {
    expect(ResumeProbePolicy.planFor(const Duration(minutes: 2)).skip, isTrue);
  });

  test('a long background skips the probe', () {
    expect(ResumeProbePolicy.planFor(const Duration(hours: 3)).skip, isTrue);
  });

  test('a background just under two minutes still probes', () {
    final plan = ResumeProbePolicy.planFor(const Duration(seconds: 119));
    expect(plan.skip, isFalse);
  });

  test('a short background caps the probe at two seconds', () {
    final plan = ResumeProbePolicy.planFor(const Duration(seconds: 40));
    expect(plan.timeout, const Duration(seconds: 2));
  });

  test('an unknown background duration probes with the capped timeout', () {
    final plan = ResumeProbePolicy.planFor(null);
    expect(plan.timeout, const Duration(seconds: 2));
  });

  test('a long background still probes when skipping is not allowed', () {
    final plan = ResumeProbePolicy.planFor(const Duration(hours: 3),
        skipAllowed: false);
    expect(plan.skip, isFalse);
  });
}
