import 'package:flutter_test/flutter_test.dart';
import 'package:server_box/core/security/assessment.dart';

void main() {
  final at = DateTime.utc(2026, 12, 5);
  test('missing telemetry is never healthy', () {
    final r = SecurityAssessment.parse('', at);
    expect(r.covered, isFalse);
    expect(
      r.findings.map((f) => f.code),
      containsAll(['auth_gap', 'firewall_gap']),
    );
  });
  test('valid counts classify authentication burst', () {
    final r = SecurityAssessment.parse(
      'auth_failures=120\nfirewall=available',
      at,
    );
    expect(r.covered, isTrue);
    expect(r.findings.single.severity, SecuritySeverity.high);
  });
  test('untrusted text and malformed values excluded', () {
    final r = SecurityAssessment.parse(
      'secret=token\nauth_failures=-1\nfirewall=execute arbitrary command\nlisteners=3',
      at,
    );
    expect(r.checks, {'listeners': '3'});
    expect(r.aiBrief(), isNot(contains('token')));
    expect(r.aiBrief(), isNot(contains('execute arbitrary')));
  });
  test('container and privileged account risks', () {
    final r = SecurityAssessment.parse(
      'docker_privileged=2\nuid0_accounts=2',
      at,
    );
    expect(
      r.findings.map((f) => f.code),
      containsAll(['docker_privileged', 'uid0_accounts']),
    );
  });
  test('zero failures not proof of security', () {
    final r = SecurityAssessment.parse(
      'auth_failures=0\nfirewall=available',
      at,
    );
    expect(r.findings, isEmpty);
    expect(r.covered, isTrue);
  });
}
