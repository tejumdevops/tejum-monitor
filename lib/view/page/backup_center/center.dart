import 'dart:convert';

import 'package:fl_pi_llm_ui/fl_pi_llm_ui.dart' show Composer;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:server_box/core/backup/policy.dart';
import 'package:server_box/core/operations/activity.dart';
import 'package:server_box/core/operations/journal.dart';
import 'package:server_box/data/provider/ai/agent_scope.dart';
import 'package:server_box/data/provider/server/all.dart';
import 'package:server_box/data/provider/server/single.dart';
import 'package:server_box/data/store/stores.dart';
import 'package:server_box/view/page/agent/view.dart';

class BackupCenter extends ConsumerStatefulWidget {
  const BackupCenter({super.key});
  @override
  ConsumerState<BackupCenter> createState() => _BackupCenterState();
}

class _BackupCenterState extends ConsumerState<BackupCenter> {
  final paths = TextEditingController();
  final id = TextEditingController();
  String? source, destination;
  String status = 'No job checked';
  final snapshot = TextEditingController();
  List<String> snapshots = [];
  final fleet = <String, String>{};
  BackupInventory? inventory;
  bool busy = false, daily = false;
  int hour = 2;
  @override
  void dispose() {
    snapshot.dispose();
    paths.dispose();
    id.dispose();
    super.dispose();
  }

  BackupPolicy policy() => BackupPolicy(
    id: id.text.trim(),
    sourceId: source ?? '',
    destinationId: destination ?? '',
    paths: paths.text
        .split('\n')
        .map((v) => v.trim())
        .where((v) => v.isNotEmpty)
        .toList(),
    hourUtc: hour,
    daily: daily,
  );
  Future<void> run(String action) async {
    final sid = source;
    if (busy || sid == null) return;
    setState(() => busy = true);
    try {
      final exec = await ref
          .read(serverProvider(sid).notifier)
          .ensureUnattendedExec();
      if (action == 'discover') {
        final r = await exec
            .run(backupDiscovery, entry: 'sh')
            .timeout(const Duration(seconds: 30));
        if (!r.succeeded) throw StateError('Discovery failed');
        if (mounted)
          setState(() => inventory = BackupInventory.parse(r.stdout));
      } else {
        final p = policy();
        final described = await exec
            .run(p.command('describe'), entry: 'sh')
            .timeout(const Duration(seconds: 30));
        if (!described.succeeded ||
            !p.matchesProvisioned(described.stdout.trim())) {
          throw StateError('Provisioned policy does not match draft');
        }
        final r = await exec
            .run(
              action == 'restore'
                  ? p.restoreCommand(snapshot.text.trim())
                  : p.command(action),
              entry: 'sh',
            )
            .timeout(const Duration(seconds: 30));
        recordOps(
          sid,
          action.startsWith('restore') ? OpsKind.recovery : OpsKind.backup,
          !r.succeeded
              ? OpsOutcome.failed
              : const {'start', 'restore'}.contains(action)
              ? OpsOutcome.requested
              : OpsOutcome.success,
          action,
        );
        if (mounted && action == 'snapshots' && r.succeeded) {
          final rows = jsonDecode(r.stdout) as List<dynamic>;
          setState(() {
            snapshots = rows
                .map((e) => (e as Map<String, dynamic>)['id'] as String)
                .where((v) => RegExp(r'^[a-f0-9]{64}$').hasMatch(v))
                .toList();
            snapshot.clear();
          });
        }
        if (mounted)
          setState(
            () => status = r.succeeded
                ? r.stdout.trim().split('\n').take(12).join('\n')
                : 'Operation failed or agent unavailable',
          );
      }
    } catch (_) {
      recordOps(
        sid,
        action.startsWith('restore') ? OpsKind.recovery : OpsKind.backup,
        OpsOutcome.unavailable,
        action,
      );
      if (mounted)
        setState(
          () => status = 'Operation unavailable. Verify connectivity, agent and exact provisioned policy match.',
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> confirm(String action) async {
    BackupPolicy p;
    try {
      p = policy();
    } catch (_) {
      setState(
        () => status = 'Invalid policy. Select two distinct servers and valid absolute paths.',
      );
      return;
    }
    if (action == 'restore' && !snapshots.contains(snapshot.text.trim())) {
      setState(
        () => status = 'Select a snapshot returned by the current repository.',
      );
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Authorize $action?'),
        content: Text(
          action == 'restore'
              ? 'Restore snapshot ${snapshot.text} into a new private recovery directory on the provisioned source. No live files are overwritten. Review disk capacity independently before proceeding.'
              : 'Policy ${p.id} on source ${p.sourceId}. The server-side policy must be provisioned and verified independently. This action uses that policy, not unverified AI commands.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Authorize'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) await run(action);
  }

  Future<void> refreshFleet() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      for (final raw in Stores.setting.tejumBackupPolicies.fetch()) {
        BackupPolicy p;
        try {
          p = BackupPolicy.decode(raw);
        } catch (_) {
          continue;
        }
        if (!mounted) break;
        final key = '${p.sourceId}/${p.id}';
        try {
          final exec = await ref
              .read(serverProvider(p.sourceId).notifier)
              .ensureUnattendedExec()
              .timeout(const Duration(seconds: 30));
          final d = await exec
              .run(p.command('describe'), entry: 'sh')
              .timeout(const Duration(seconds: 30));
          if (!d.succeeded || !p.matchesProvisioned(d.stdout.trim()))
            throw StateError('Policy mismatch');
          final r = await exec
              .run(p.command('status'), entry: 'sh')
              .timeout(const Duration(seconds: 30));
          if (!r.succeeded) throw StateError('Status unavailable');
          final j = jsonDecode(r.stdout) as Map<String, dynamic>;
          final state = j['status'];
          if (!const [
            'never_run',
            'running',
            'success',
            'failed',
          ].contains(state))
            throw StateError('Unknown state');
          if (mounted)
            setState(
              () => fleet[key] =
                  '$state · last success: ${j['last_success'] ?? 'unverified'}',
            );
        } catch (_) {
          if (mounted)
            setState(() => fleet[key] = 'Unavailable / policy not verified');
        }
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void recoveryAdvisor() {
    final scope = AgentScope.terminal(source!);
    Composer.draftScope = scope;
    Composer.draft.value = 'Prepare a recovery and migration checklist for an isolated filesystem restore. Do not execute commands. Include capacity, application consistency, DNS cutover approval, validation and rollback. Never treat a filesystem backup as bootable VM or database-consistent.';
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('AI Recovery & Migration Advisor')),
          body: AgentConversationView(scope: scope, compact: true),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final servers = ref.watch(serversProvider).servers;
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        const Text(
          'Backup Center',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
        ),
        const Text(
          'Encrypted filesystem backup policies. Database and VM consistency require separate native adapters.',
        ),
        DropdownButton<String>(
          isExpanded: true,
          hint: const Text('Source server'),
          value: servers.containsKey(source) ? source : null,
          items: [
            for (final e in servers.entries)
              DropdownMenuItem(value: e.key, child: Text(e.value.name)),
          ],
          onChanged: busy
              ? null
              : (v) => setState(() {
                  source = v;
                  if (destination == v) destination = null;
                  inventory = null;
                  snapshots = [];
                  snapshot.clear();
                  status = 'No job checked';
                }),
        ),
        DropdownButton<String>(
          isExpanded: true,
          hint: const Text('Backup destination'),
          value: servers.containsKey(destination) && destination != source
              ? destination
              : null,
          items: [
            for (final e in servers.entries)
              if (e.key != source)
                DropdownMenuItem(value: e.key, child: Text(e.value.name)),
          ],
          onChanged: busy
              ? null
              : (v) => setState(() {
                  destination = v;
                  snapshots = [];
                  snapshot.clear();
                }),
        ),
        const Text(
          'Destination selection is a planning label until the server repository is independently configured and verified.',
        ),
        FilledButton.icon(
          onPressed: busy || source == null ? null : () => run('discover'),
          icon: const Icon(Icons.search),
          label: const Text('Discover workloads'),
        ),
        if (inventory case final inv?) ...[
          for (final e in inv.tools.entries)
            ListTile(
              dense: true,
              title: Text(e.key),
              trailing: Text(e.value ? 'Detected' : 'Not detected'),
            ),
          OutlinedButton.icon(
            onPressed: () {
              final scope = AgentScope.terminal(source!);
              Composer.draftScope = scope;
              Composer.draft.value =
                  'Review this sanitized inventory. Do not execute tools or commands. Recommend a backup manifest and consistency requirements. Evidence: ${inv.aiBrief}';
              Navigator.of(context, rootNavigator: true).push(
                MaterialPageRoute<void>(
                  builder: (_) => Scaffold(
                    appBar: AppBar(title: const Text('AI Backup Advisor')),
                    body: AgentConversationView(scope: scope, compact: true),
                  ),
                ),
              );
            },
            icon: const Icon(Icons.auto_awesome),
            label: const Text('AI Backup Advisor'),
          ),
        ],
        TextField(
          controller: id,
          enabled: !busy,
          decoration: const InputDecoration(labelText: 'Provisioned policy ID'),
        ),
        TextField(
          controller: paths,
          enabled: !busy,
          maxLines: 4,
          decoration: const InputDecoration(
            labelText: 'Planned absolute paths (one per line)',
          ),
        ),
        SwitchListTile(
          title: const Text('Daily schedule (UTC)'),
          value: daily,
          onChanged: busy ? null : (v) => setState(() => daily = v),
        ),
        if (daily)
          DropdownButton<int>(
            value: hour,
            items: [
              for (var h = 0; h < 24; h++)
                DropdownMenuItem(
                  value: h,
                  child: Text('${h.toString().padLeft(2, "0")}:00 UTC'),
                ),
            ],
            onChanged: busy ? null : (v) => setState(() => hour = v ?? 2),
          ),
        OutlinedButton(
          onPressed: busy
              ? null
              : () {
                  try {
                    final p = policy();
                    final rows = Stores.setting.tejumBackupPolicies
                        .fetch()
                        .where((r) {
                          try {
                            return BackupPolicy.decode(r).id != p.id;
                          } catch (_) {
                            return false;
                          }
                        })
                        .toList();
                    Stores.setting.tejumBackupPolicies.put([
                      ...rows,
                      p.encode(),
                    ]);
                    setState(
                      () => status = 'Draft saved locally; not provisioned.',
                    );
                  } catch (_) {
                    setState(() => status = 'Invalid draft');
                  }
                },
          child: const Text('Save policy draft'),
        ),
        for (final raw in Stores.setting.tejumBackupPolicies.fetch())
          Builder(
            builder: (_) {
              try {
                final p = BackupPolicy.decode(raw);
                return ListTile(
                  title: Text(p.id),
                  subtitle: const Text('Local draft'),
                  onTap: busy
                      ? null
                      : () => setState(() {
                          id.text = p.id;
                          paths.text = p.paths.join('\n');
                          source = p.sourceId;
                          destination = p.destinationId;
                          daily = p.daily;
                          hour = p.hourUtc;
                          inventory = null;
                          snapshots = [];
                          snapshot.clear();
                        }),
                );
              } catch (_) {
                return const SizedBox.shrink();
              }
            },
          ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton(
              onPressed: busy ? null : () => run('check'),
              child: const Text('Check repository'),
            ),
            FilledButton(
              onPressed: busy ? null : () => confirm('start'),
              child: const Text('Start configured backup'),
            ),
            OutlinedButton(
              onPressed: busy ? null : () => run('status'),
              child: const Text('Job status'),
            ),
          ],
        ),
        const Divider(),
        const Text(
          'Recovery and migration',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        const Text(
          'Restore into a new private directory only. Cross-server transfer and production cutover are not automated.',
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton(
              onPressed: busy ? null : () => run('snapshots'),
              child: const Text('List snapshots'),
            ),
            OutlinedButton(
              onPressed: busy ? null : () => run('restore-status'),
              child: const Text('Restore status'),
            ),
            OutlinedButton(
              onPressed: busy ? null : () => run('protection'),
              child: const Text('Protection status'),
            ),
            OutlinedButton(
              onPressed: busy || source == null ? null : recoveryAdvisor,
              child: const Text('AI recovery advisor'),
            ),
          ],
        ),
        if (snapshots.isNotEmpty)
          DropdownButton<String>(
            isExpanded: true,
            hint: const Text('Select snapshot'),
            value: snapshots.contains(snapshot.text) ? snapshot.text : null,
            items: [
              for (final v in snapshots)
                DropdownMenuItem(value: v, child: Text(v.substring(0, 16))),
            ],
            onChanged: busy
                ? null
                : (v) => setState(() => snapshot.text = v ?? ''),
          ),
        FilledButton.icon(
          onPressed: busy || snapshot.text.isEmpty
              ? null
              : () => confirm('restore'),
          icon: const Icon(Icons.restore),
          label: const Text('Restore to isolated directory'),
        ),
        const Divider(),
        const Text(
          'Fleet backup dashboard',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        OutlinedButton(
          onPressed: busy ? null : refreshFleet,
          child: const Text('Refresh all policy statuses'),
        ),
        for (final e in fleet.entries)
          ListTile(title: Text(e.key), subtitle: Text(e.value)),
        const Text(
          'No automatic deletion or pruning. Storage immutability must be verified independently.',
        ),
        if (busy) const LinearProgressIndicator(),
        Text(status),
        const Text(
          'Scheduling requires a separately installed and verified server timer. No scheduling changes are made from this draft screen.',
        ),
      ],
    );
  }
}
