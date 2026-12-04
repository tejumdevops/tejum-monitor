import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:server_box/data/store/stores.dart';
import 'package:server_box/core/ssh_discovery/ssh_config.dart';
import 'package:server_box/view/widget/ssh_discovery/view.dart';
import 'package:server_box/view/page/setting/seq/srv_func_seq.dart';

class TejumStudio extends StatefulWidget {
  const TejumStudio({super.key});
  @override
  State<TejumStudio> createState() => _TejumStudioState();
}

class _TejumStudioState extends State<TejumStudio> {
  Map<String, dynamic> _layouts() {
    try {
      return Map<String, dynamic>.from(
        jsonDecode(Stores.setting.tejumSavedLayouts.fetch()) as Map,
      );
    } catch (_) {
      return {};
    }
  }

  Future<void> _saveLayout() async {
    var name = '';
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Save layout preset'),
        content: TextField(
          autofocus: true,
          maxLength: 50,
          onChanged: (v) => name = v.trim(),
          decoration: const InputDecoration(labelText: 'Preset name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (accepted != true || name.isEmpty || !mounted) return;
    final s = Stores.setting;
    final layouts = _layouts();
    layouts[name] = {
      'style': s.tejumCardStyle.fetch(),
      'dense': s.tejumDense.fetch(),
      'metrics': s.tejumMetrics.fetch(),
      'alerts': s.tejumShowAlerts.fetch(),
      'overview': s.tejumShowOverview.fetch(),
      'compact': s.tejumCompactCards.fetch(),
      'left': s.tejumDockLeft.fetch(),
      'tools': s.tejumTerminalTools.fetch(),
      'graph': s.tejumGraphStyle.fetch(),
    };
    s.tejumSavedLayouts.put(jsonEncode(layouts));
    setState(() {});
  }

  void _applyLayout(Map<dynamic, dynamic> data) {
    final s = Stores.setting;
    s.tejumCardStyle.put(data['style'] as String);
    s.tejumDense.put(data['dense'] as bool);
    s.tejumMetrics.put(List<String>.from(data['metrics'] as List));
    s.tejumShowAlerts.put(data['alerts'] as bool);
    s.tejumShowOverview.put(data['overview'] as bool);
    s.tejumCompactCards.put(data['compact'] as bool);
    s.tejumDockLeft.put(data['left'] as bool);
    s.tejumTerminalTools.put(data['tools'] as bool);
    s.tejumGraphStyle.put(data['graph'] as String? ?? 'bar');
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s = Stores.setting;
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        const Text(
          'Customize Studio',
          style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
        ),
        const Text('Dashboard, server cards and terminal'),
        OutlinedButton.icon(
          onPressed: _saveLayout,
          icon: const Icon(Icons.save),
          label: const Text('Save current layout'),
        ),
        for (final entry in _layouts().entries)
          ListTile(
            title: Text(entry.key),
            onTap: () => _applyLayout(entry.value as Map),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Delete layout',
              onPressed: () {
                final layouts = _layouts()..remove(entry.key);
                s.tejumSavedLayouts.put(jsonEncode(layouts));
                setState(() {});
              },
            ),
          ),
        const Text('Resource indicator style'),
        Wrap(
          spacing: 6,
          children: [
            for (final style in ['bar', 'ring', 'number'])
              ChoiceChip(
                label: Text(style),
                selected: s.tejumGraphStyle.fetch() == style,
                onSelected: (_) {
                  s.tejumGraphStyle.put(style);
                  setState(() {});
                },
              ),
          ],
        ),

        const SizedBox(height: 12),
        Wrap(
          spacing: 6,
          children: [
            for (final preset in ['Balanced', 'Ops compact', 'Terminal first'])
              ActionChip(
                label: Text(preset),
                onPressed: () {
                  s.tejumShowOverview.put(preset != 'Terminal first');
                  s.tejumCompactCards.put(true);
                  s.tejumDense.put(preset == 'Ops compact');
                  s.tejumTerminalTools.put(true);
                  s.tejumShowAlerts.put(true);
                  setState(() {});
                },
              ),
          ],
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Live style preview (sample data)'),
                const SizedBox(height: 8),
                Container(
                  padding: EdgeInsets.all(s.tejumDense.fetch() ? 8 : 16),
                  decoration: BoxDecoration(
                    color: s.tejumCardStyle.fetch() == 'tinted'
                        ? Theme.of(context).colorScheme.primaryContainer
                        : Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                  ),
                  child: Column(
                    children: [
                      const ListTile(
                        leading: Icon(Icons.dns),
                        title: Text('Example server'),
                      ),
                      for (final metric in s.tejumMetrics.fetch())
                        Row(
                          children: [
                            Expanded(child: Text(metric)),
                            Expanded(
                              child: switch (s.tejumGraphStyle.fetch()) {
                                'ring' => const Center(
                                  child: SizedBox(
                                    width: 24,
                                    height: 24,
                                    child: CircularProgressIndicator(
                                      value: .45,
                                    ),
                                  ),
                                ),
                                'number' => const Text('45%'),
                                _ => const LinearProgressIndicator(value: .45),
                              },
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final style in ['solid', 'tinted', 'outline'])
                      ChoiceChip(
                        label: Text(style),
                        selected: s.tejumCardStyle.fetch() == style,
                        onSelected: (_) {
                          s.tejumCardStyle.put(style);
                          setState(() {});
                        },
                      ),
                  ],
                ),
                SwitchListTile(
                  title: const Text('Dense spacing'),
                  value: s.tejumDense.fetch(),
                  onChanged: (v) {
                    s.tejumDense.put(v);
                    setState(() {});
                  },
                ),
                SwitchListTile(
                  title: const Text('Alert strip'),
                  value: s.tejumShowAlerts.fetch(),
                  onChanged: (v) {
                    s.tejumShowAlerts.put(v);
                    setState(() {});
                  },
                ),
                const Text('Visible metrics — drag to reorder'),
                ReorderableListView(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  onReorderItem: (a, b) {
                    final values = s.tejumMetrics.fetch().toList();
                    values.insert(b, values.removeAt(a));
                    s.tejumMetrics.put(values);
                    setState(() {});
                  },
                  children: [
                    for (final metric in s.tejumMetrics.fetch())
                      ListTile(
                        key: ValueKey(metric),
                        title: Text(metric),
                        leading: IconButton(
                          icon: const Icon(Icons.remove_circle_outline),
                          onPressed: () {
                            s.tejumMetrics.put(
                              s.tejumMetrics
                                  .fetch()
                                  .where((m) => m != metric)
                                  .toList(),
                            );
                            setState(() {});
                          },
                        ),
                      ),
                  ],
                ),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final metric in [
                      'cpu',
                      'mem',
                      'disk',
                      'swap',
                      'netSpeed',
                      'temp',
                      'gpu',
                      'battery',
                    ].where((m) => !s.tejumMetrics.fetch().contains(m)))
                      ActionChip(
                        label: Text('+ $metric'),
                        onPressed: () {
                          s.tejumMetrics.put([
                            ...s.tejumMetrics.fetch(),
                            metric,
                          ]);
                          setState(() {});
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 12),
        Card(
          child: Column(
            children: [
              SwitchListTile(
                title: const Text('Infrastructure overview'),
                value: s.tejumShowOverview.fetch(),
                onChanged: (v) {
                  s.tejumShowOverview.put(v);
                  setState(() {});
                },
              ),
              SwitchListTile(
                title: const Text('Compact multicolour cards'),
                value: s.tejumCompactCards.fetch(),
                onChanged: (v) {
                  s.tejumCompactCards.put(v);
                  setState(() {});
                },
              ),
              SwitchListTile(
                title: const Text('Shortcut dock on left'),
                value: s.tejumDockLeft.fetch(),
                onChanged: (v) {
                  s.tejumDockLeft.put(v);
                  setState(() {});
                },
              ),
              SwitchListTile(
                title: const Text('Terminal quick tools'),
                value: s.tejumTerminalTools.fetch(),
                onChanged: (v) {
                  s.tejumTerminalTools.put(v);
                  setState(() {});
                },
              ),
              ListTile(
                leading: const Icon(Icons.reorder),
                title: const Text('Reorder shortcuts'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const ServerFuncBtnsOrderPage(),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: () {
            s.tejumCardStyle.put('solid');
            s.tejumDense.put(false);
            s.tejumShowAlerts.put(true);
            s.tejumMetrics.put(['cpu', 'mem', 'disk', 'swap', 'netSpeed']);
            s.tejumShowOverview.put(true);
            s.tejumCompactCards.put(true);
            s.tejumDockLeft.put(false);
            s.tejumTerminalTools.put(true);
            setState(() {});
          },
          child: const Text('Reset layout defaults'),
        ),
        const Text('Layout changes apply when reopening the relevant screen.'),
      ],
    );
  }
}

class TejumMigrationPage extends StatelessWidget {
  const TejumMigrationPage({super.key});
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      const Text(
        'Move your SSH hosts',
        style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 12),
      const Text(
        'Export hosts from your previous client in OpenSSH configuration format if supported. Import only files you trust. Review each host and jump chain before adding it.',
      ),
      const SizedBox(height: 12),
      FilledButton.icon(
        onPressed: () => showSshDiscoverySheet(
          context,
          sources: const [SshConfigDiscovery()],
        ),
        icon: const Icon(Icons.upload_file),
        label: const Text('Import OpenSSH hosts'),
      ),
      const SizedBox(height: 16),
      const Text(
        'Private keys and passwords must be migrated separately using Keychain. Hardware-bound keys may require re-enrolment. Keep your old client until connections and backups are verified.',
      ),
    ],
  );
}
