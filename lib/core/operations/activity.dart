import 'dart:convert';

enum OpsKind { security, backup, recovery, agent }

enum OpsOutcome { requested, success, failed, unavailable }

class OpsEvent {
  const OpsEvent(this.at, this.serverId, this.kind, this.outcome, this.action);
  final DateTime at;
  final String serverId, action;
  final OpsKind kind;
  final OpsOutcome outcome;
  String encode() => jsonEncode({
    'at': at.toUtc().toIso8601String(),
    'server': serverId,
    'kind': kind.name,
    'outcome': outcome.name,
    'action': action,
  });
  static OpsEvent? decode(String raw) {
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      final action = j['action'] as String;
      final server = j['server'] as String;
      if (server.isEmpty ||
          server.length > 256 ||
          !RegExp(r'^[a-z_-]{1,32}$').hasMatch(action))
        return null;
      return OpsEvent(
        DateTime.parse(j['at'] as String),
        server,
        OpsKind.values.byName(j['kind'] as String),
        OpsOutcome.values.byName(j['outcome'] as String),
        action,
      );
    } catch (_) {
      return null;
    }
  }

  static List<String> append(List<String> previous, OpsEvent event) => [
    event.encode(),
    ...previous.where((r) => decode(r) != null),
  ].take(500).toList();
}
