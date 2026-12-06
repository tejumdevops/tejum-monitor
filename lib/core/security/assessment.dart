import 'dart:convert';

enum SecuritySeverity { info, warning, high }

class SecurityFinding {
  const SecurityFinding(this.code, this.severity, this.message);
  final String code;
  final SecuritySeverity severity;
  final String message;
}

class SecurityAssessment {
  const SecurityAssessment({
    required this.at,
    required this.checks,
    required this.findings,
  });
  final DateTime at;
  final Map<String, String> checks;
  final List<SecurityFinding> findings;
  bool get authCovered => int.tryParse(checks['auth_failures'] ?? '') != null;
  bool get covered => authCovered && checks['firewall'] == 'available';
  static SecurityAssessment parse(String output, DateTime at) {
    final checks = <String, String>{};
    const keys = {
      'auth_failures',
      'firewall',
      'fail2ban',
      'csf',
      'cphulk',
      'modsecurity',
      'imunify',
      'clamav',
      'lynis',
      'auditd',
      'wazuh',
      'docker',
      'listeners',
      'fail2ban_banned',
      'docker_privileged',
      'uid0_accounts',
    };
    for (final line in const LineSplitter().convert(output)) {
      final split = line.indexOf('=');
      if (split < 1) continue;
      final key = line.substring(0, split);
      final value = line.substring(split + 1).trim();
      if (!keys.contains(key)) continue;
      if (const {
        'auth_failures',
        'listeners',
        'fail2ban_banned',
        'docker_privileged',
        'uid0_accounts',
      }.contains(key)) {
        final n = int.tryParse(value);
        if (n != null && n >= 0) checks[key] = n.toString();
      } else if (const {
        'available',
        'not_found',
        'unavailable',
        'installed',
      }.contains(value)) {
        checks[key] = value;
      }
    }
    final findings = <SecurityFinding>[];
    final failures = int.tryParse(checks['auth_failures'] ?? '');
    if (failures != null && failures >= 10) {
      findings.add(
        SecurityFinding(
          'auth_burst',
          failures >= 100 ? SecuritySeverity.high : SecuritySeverity.warning,
          '$failures failed SSH authentication records in the last hour. Investigate; this does not establish compromise.',
        ),
      );
    }
    if (failures == null) {
      findings.add(
        const SecurityFinding(
          'auth_gap',
          SecuritySeverity.info,
          'Authentication evidence unavailable.',
        ),
      );
    }
    if (checks['firewall'] != 'available') {
      findings.add(
        const SecurityFinding(
          'firewall_gap',
          SecuritySeverity.info,
          'Firewall rules could not be inspected.',
        ),
      );
    }
    for (final (key, message) in [
      (
        'docker_privileged',
        'Privileged Docker containers detected. Review whether elevated access is necessary.',
      ),
      (
        'uid0_accounts',
        'Multiple UID 0 accounts detected. Verify authorization.',
      ),
    ]) {
      final count = int.tryParse(checks[key] ?? '');
      if (count != null && count > (key == 'uid0_accounts' ? 1 : 0)) {
        findings.add(SecurityFinding(key, SecuritySeverity.warning, message));
      }
    }
    return SecurityAssessment(
      at: at,
      checks: Map.unmodifiable(checks),
      findings: List.unmodifiable(findings),
    );
  }

  /// Only validated numeric aggregates and known enumerated states leave the collector.
  String aiBrief() => jsonEncode({
    'observed_at': at.toUtc().toIso8601String(),
    'checks': checks,
    'findings': [
      for (final f in findings)
        {'code': f.code, 'severity': f.severity.name, 'message': f.message},
    ],
  });
}

/// Fixed read-only script. No caller or model input is interpolated.
const securityAuditScript = r'''
export LC_ALL=C
if command -v journalctl >/dev/null 2>&1; then
  if logs=$(journalctl --since '1 hour ago' -u sshd -u ssh --no-pager -q 2>/dev/null) && [ -n "$logs" ]; then
    printf 'auth_failures=%s\n' "$(printf '%s\n' "$logs" | grep -Ec 'Failed password|Failed publickey|authentication failure')"
  fi
fi
if { command -v nft >/dev/null 2>&1 && nft list ruleset >/dev/null 2>&1; } || { command -v iptables >/dev/null 2>&1 && iptables -S >/dev/null 2>&1; }; then
  echo firewall=available
else
  echo firewall=unavailable
fi
check_tool() {
  if command -v "$2" >/dev/null 2>&1; then printf '%s=installed\n' "$1"; else printf '%s=not_found\n' "$1"; fi
}
check_tool fail2ban fail2ban-client
check_tool csf csf
check_tool clamav clamscan
check_tool lynis lynis
check_tool auditd auditctl
check_tool docker docker
if command -v fail2ban-client >/dev/null 2>&1 && bans=$(fail2ban-client banned 2>/dev/null); then
  # Only count unique addresses in the JSON-like output; no addresses leave the host.
  if command -v python3 >/dev/null 2>&1; then
    count=$(printf '%s' "$bans" | python3 -c 'import ast,sys,ipaddress; a=ast.literal_eval(sys.stdin.read()); print(len({str(ipaddress.ip_address(ip)) for j in a for ips in j.values() for ip in ips}))' 2>/dev/null) && printf 'fail2ban_banned=%s\n' "$count"
  fi
fi
if [ -r /etc/passwd ]; then
  awk -F: '$3 == 0 { n++ } END { printf "uid0_accounts=%d\n",n }' /etc/passwd
fi
if command -v docker >/dev/null 2>&1 && ids=$(docker ps -q 2>/dev/null); then
  if [ -z "$ids" ]; then echo docker_privileged=0
  elif flags=$(docker inspect --format '{{.HostConfig.Privileged}}' $ids 2>/dev/null); then
    printf 'docker_privileged=%s\n' "$(printf '%s\n' "$flags" | grep -c '^true$')"
  fi
fi
if [ -d /etc/apache2/mods-enabled ] && [ -e /etc/apache2/mods-enabled/security2.load ]; then echo modsecurity=installed; fi
if [ -x /usr/local/cpanel/bin/cphulk_pam_ctl ]; then echo cphulk=installed; else echo cphulk=not_found; fi
if [ -d /var/ossec ]; then echo wazuh=installed; else echo wazuh=not_found; fi
check_tool imunify imunify360-agent
if command -v ss >/dev/null 2>&1 && listeners=$(ss -H -lntu 2>/dev/null); then
  printf 'listeners=%s\n' "$(printf '%s\n' "$listeners" | grep -c .)"
fi
''';
