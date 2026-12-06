import 'dart:convert';

/// A repository is provisioned independently on the source server. Credentials
/// remain in the protected server-side environment, never in app settings.
class BackupPolicy {
  BackupPolicy({
    required this.id,
    required this.sourceId,
    required this.destinationId,
    required List<String> paths,
    required this.hourUtc,
    required this.daily,
  }) : paths = List.unmodifiable(paths) {
    if (!RegExp(r'^[a-zA-Z0-9_-]{1,64}$').hasMatch(id) ||
        sourceId.isEmpty ||
        destinationId.isEmpty ||
        sourceId == destinationId ||
        paths.isEmpty ||
        paths.length > 64 ||
        !paths.every(validPath) ||
        hourUtc < 0 ||
        hourUtc > 23) {
      throw const FormatException('Invalid backup policy');
    }
  }
  final String id, sourceId, destinationId;
  final List<String> paths;
  final int hourUtc;
  final bool daily;
  static bool validPath(String p) {
    if (!RegExp(r'^/[A-Za-z0-9._/-]+$').hasMatch(p)) return false;
    if (p.split('/').any((s) => s == '.' || s == '..')) return false;
    if (p.contains('//') || p.endsWith('/')) return false;
    return !const [
      '/proc',
      '/sys',
      '/dev',
      '/run',
      '/tmp',
      '/var/tmp',
    ].any((v) => p == v || p.startsWith('$v/'));
  }

  String encode() => jsonEncode({
    'id': id,
    'source': sourceId,
    'destination': destinationId,
    'paths': paths,
    'hourUtc': hourUtc,
    'daily': daily,
  });
  factory BackupPolicy.decode(String raw) {
    final j = jsonDecode(raw) as Map<String, dynamic>;
    return BackupPolicy(
      id: j['id'] as String,
      sourceId: j['source'] as String,
      destinationId: j['destination'] as String,
      paths: List<String>.from(j['paths'] as List),
      hourUtc: j['hourUtc'] as int,
      daily: j['daily'] as bool,
    );
  }

  /// Only fixed arguments and validated identifiers are allowed.
  String command(String action) {
    if (!const {
      'check',
      'start',
      'status',
      'describe',
      'snapshots',
      'restore-status',
      'protection',
    }.contains(action)) {
      throw const FormatException('Unsupported action');
    }
    return 'tejum-backup $action $id';
  }

  String restoreCommand(String snapshot) {
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(snapshot)) {
      throw const FormatException('Full snapshot ID required');
    }
    return 'tejum-backup restore $id $snapshot';
  }

  bool matchesProvisioned(String raw) {
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      final actual = List<String>.from(j['paths'] as List);
      return j['id'] == id &&
          j['destination_id'] == destinationId &&
          j['daily'] == daily &&
          j['hour_utc'] == hourUtc &&
          actual.length == paths.length &&
          List.generate(
            paths.length,
            (i) => actual[i] == paths[i],
          ).every((v) => v);
    } catch (_) {
      return false;
    }
  }

  String get manifest => jsonEncode({
    'id': id,
    'paths': paths,
    'hour_utc': hourUtc,
    'daily': daily,
  });
}

class BackupInventory {
  const BackupInventory(this.tools);
  final Map<String, bool> tools;
  static BackupInventory parse(String raw) {
    final result = <String, bool>{};
    for (final line in const LineSplitter().convert(raw)) {
      final parts = line.split('=');
      if (parts.length == 2 &&
          const {
            'restic',
            'docker',
            'mysql',
            'postgres',
            'mongo',
            'cpanel',
            'libvirt',
            'nginx',
            'apache',
            'agent',
          }.contains(parts[0]) &&
          const {'yes', 'no'}.contains(parts[1])) {
        result[parts[0]] = parts[1] == 'yes';
      }
    }
    return BackupInventory(Map.unmodifiable(result));
  }

  String get aiBrief => jsonEncode({
    'detected_tools': tools,
    'limitations': 'Tool availability only. Database and VM consistency, actual paths, permissions and destination must be verified independently.',
  });
}

const backupDiscovery = r'''
export LC_ALL=C
check(){ if command -v "$2" >/dev/null 2>&1; then printf '%s=yes\n' "$1"; else printf '%s=no\n' "$1"; fi; }
check restic restic
check docker docker
check mysql mysqldump
check postgres pg_dump
check mongo mongodump
check libvirt virsh
check nginx nginx
check apache apachectl
check agent tejum-backup
if [ -d /usr/local/cpanel ]; then echo cpanel=yes; else echo cpanel=no; fi
''';
