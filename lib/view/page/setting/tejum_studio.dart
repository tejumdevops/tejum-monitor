import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:server_box/data/store/stores.dart';
import 'package:server_box/view/page/server/card/tejum_dashboard.dart';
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
      'tejumCardLayout': s.tejumCardLayout.fetch(),
      'tejumCardDensity': s.tejumCardDensity.fetch(),
      'tejumShowIP': s.tejumShowIP.fetch(),
      'tejumShowConnection': s.tejumShowConnection.fetch(),
      'tejumShowUpdated': s.tejumShowUpdated.fetch(),
      'tejumShowNetwork': s.tejumShowNetwork.fetch(),
      'tejumShowSSH': s.tejumShowSSH.fetch(),
      'tejumShowSFTP': s.tejumShowSFTP.fetch(),
      'tejumCriticalFirst': s.tejumCriticalFirst.fetch(),

      'dense': s.tejumDense.fetch(),
      'metrics': s.tejumMetrics.fetch(),
      'alerts': s.tejumShowAlerts.fetch(),
      'overview': s.tejumShowOverview.fetch(),
      'compact': s.tejumCompactCards.fetch(),
      'left': s.tejumDockLeft.fetch(),
      'tools': s.tejumTerminalTools.fetch(),
      'graph': s.tejumGraphStyle.fetch(),
      'trends': s.tejumShowTrends.fetch(),
      'dockSize': s.tejumDockSize.fetch(),
      'dockTransparent': s.tejumDockTransparent.fetch(),
      'dashboardOrder': s.tejumDashboardOrder.fetch(),
      'serverColors': s.tejumServerColors.fetch(),
    };
    s.tejumSavedLayouts.put(jsonEncode(layouts));
    setState(() {});
  }

  void _applyLayout(Map<dynamic, dynamic> data) {
    final s = Stores.setting;
    s.tejumCardStyle.put(data['style'] as String);
    s.tejumCardLayout.put(data['tejumCardLayout'] as String? ?? 'balanced');
    s.tejumCardDensity.put(data['tejumCardDensity'] as String? ?? 'compact');
    s.tejumShowIP.put(data['tejumShowIP'] as bool? ?? true);
    s.tejumShowConnection.put(data['tejumShowConnection'] as bool? ?? true);
    s.tejumShowUpdated.put(data['tejumShowUpdated'] as bool? ?? true);
    s.tejumShowNetwork.put(data['tejumShowNetwork'] as bool? ?? true);
    s.tejumShowSSH.put(data['tejumShowSSH'] as bool? ?? true);
    s.tejumShowSFTP.put(data['tejumShowSFTP'] as bool? ?? true);
    s.tejumCriticalFirst.put(data['tejumCriticalFirst'] as bool? ?? true);

    s.tejumDense.put(data['dense'] as bool);
    s.tejumMetrics.put(List<String>.from(data['metrics'] as List));
    s.tejumShowAlerts.put(data['alerts'] as bool);
    s.tejumShowOverview.put(data['overview'] as bool);
    s.tejumCompactCards.put(data['compact'] as bool);
    s.tejumDockLeft.put(data['left'] as bool);
    s.tejumTerminalTools.put(data['tools'] as bool);
    s.tejumGraphStyle.put(data['graph'] as String? ?? 'bar');
    s.tejumShowTrends.put(data['trends'] as bool? ?? true);
    s.tejumDockSize.put(data['dockSize'] as String? ?? 'medium');
    s.tejumDockTransparent.put(data['dockTransparent'] as bool? ?? false);
    s.tejumDashboardOrder.put(
      List<String>.from(
        data['dashboardOrder'] as List? ?? ['counts', 'resources', 'alerts'],
      ),
    );
    s.tejumServerColors.put(
      List<String>.from(data['serverColors'] as List? ?? []),
    );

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
        Card(
          child: ExpansionTile(
            title: const Text('Dashboard widgets'),
            subtitle: const Text('Reorder sections and show trends'),
            children: [
              SwitchListTile(
                title: const Text('Historical sparklines'),
                value: s.tejumShowTrends.fetch(),
                onChanged: (v) {
                  s.tejumShowTrends.put(v);
                  setState(() {});
                },
              ),
              ReorderableListView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                onReorderItem: (a, b) {
                  final values = s.tejumDashboardOrder.fetch().toList();
                  values.insert(b, values.removeAt(a));
                  s.tejumDashboardOrder.put(values);
                  setState(() {});
                },
                children: [
                  for (final (index, item)
                      in s.tejumDashboardOrder.fetch().indexed)
                    ListTile(
                      key: ValueKey(item),
                      title: Text(switch (item) {
                        'counts' => 'Server counts',
                        'resources' => 'Resource KPIs',
                        _ => 'Alert strip',
                      }),
                      trailing: ReorderableDragStartListener(
                        index: index,
                        child: const Icon(Icons.drag_handle),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        Card(
          child: ExpansionTile(
            title: const Text('Server colours'),
            subtitle: const Text('Choose a colour for each server'),
            children: [
              for (final server in Stores.server.fetch())
                ListTile(
                  title: Text(server.name),
                  leading: Icon(Icons.dns, color: tejumServerAccent(server.id)),
                  trailing: PopupMenuButton<int>(
                    tooltip: 'Choose server colour',
                    onSelected: (index) {
                      final values = s.tejumServerColors
                          .fetch()
                          .where((v) => !v.startsWith('${server.id}|'))
                          .toList();
                      if (index >= 0) values.add('${server.id}|$index');
                      s.tejumServerColors.put(values);
                      setState(() {});
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(value: -1, child: Text('Automatic')),
                      for (final (index, color) in tejumAccents.indexed)
                        PopupMenuItem(
                          value: index,
                          child: Row(
                            children: [
                              Icon(Icons.circle, color: color),
                              const SizedBox(width: 10),
                              Text(
                                [
                                  'Blue',
                                  'Violet',
                                  'Cyan',
                                  'Amber',
                                  'Pink',
                                  'Slate',
                                ][index],
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        Card(
          child: ExpansionTile(
            title: const Text('Shortcut dock appearance'),
            children: [
              Wrap(
                spacing: 6,
                children: [
                  for (final size in ['small', 'medium', 'large'])
                    ChoiceChip(
                      label: Text(size),
                      selected: s.tejumDockSize.fetch() == size,
                      onSelected: (_) {
                        s.tejumDockSize.put(size);
                        setState(() {});
                      },
                    ),
                ],
              ),
              SwitchListTile(
                title: const Text('Translucent dock'),
                value: s.tejumDockTransparent.fetch(),
                onChanged: (v) {
                  s.tejumDockTransparent.put(v);
                  setState(() {});
                },
              ),
            ],
          ),
        ),
        Card(
          child: ExpansionTile(
            title: const Text('Server card layouts'),
            initiallyExpanded: true,
            children: [
              for (final entry in const {
                'balanced': 'Balanced',
                'compact': 'Ultra Compact',
                'gauges': 'Circular Gauges',
                'horizontal': 'Horizontal Performance',
                'minimal': 'Minimal',
              }.entries)
                RadioListTile<String>(
                  title: Text(entry.value),
                  value: entry.key,
                  groupValue: s.tejumCardLayout.fetch(),
                  onChanged: (v) {
                    if (v != null) {
                      s.tejumCardLayout.put(v);
                      setState(() {});
                    }
                  },
                ),
              Wrap(
                spacing: 6,
                children: [
                  for (final density in ['compact', 'normal', 'spacious'])
                    ChoiceChip(
                      label: Text(density),
                      selected: s.tejumCardDensity.fetch() == density,
                      onSelected: (_) {
                        s.tejumCardDensity.put(density);
                        setState(() {});
                      },
                    ),
                ],
              ),
              SwitchListTile(
                title: const Text('Show server IP'),
                value: s.tejumShowIP.fetch(),
                onChanged: (v) {
                  s.tejumShowIP.put(v);
                  setState(() {});
                },
              ),
              SwitchListTile(
                title: const Text('Show connection status'),
                value: s.tejumShowConnection.fetch(),
                onChanged: (v) {
                  s.tejumShowConnection.put(v);
                  setState(() {});
                },
              ),
              SwitchListTile(
                title: const Text('Show last updated time'),
                value: s.tejumShowUpdated.fetch(),
                onChanged: (v) {
                  s.tejumShowUpdated.put(v);
                  setState(() {});
                },
              ),
              SwitchListTile(
                title: const Text('Show network speed'),
                value: s.tejumShowNetwork.fetch(),
                onChanged: (v) {
                  s.tejumShowNetwork.put(v);
                  setState(() {});
                },
              ),
              SwitchListTile(
                title: const Text('Show SSH shortcut'),
                value: s.tejumShowSSH.fetch(),
                onChanged: (v) {
                  s.tejumShowSSH.put(v);
                  setState(() {});
                },
              ),
              SwitchListTile(
                title: const Text('Show SFTP shortcut'),
                value: s.tejumShowSFTP.fetch(),
                onChanged: (v) {
                  s.tejumShowSFTP.put(v);
                  setState(() {});
                },
              ),
              SwitchListTile(
                title: const Text('Sort critical servers first'),
                value: s.tejumCriticalFirst.fetch(),
                onChanged: (v) {
                  s.tejumCriticalFirst.put(v);
                  setState(() {});
                },
              ),
            ],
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
            s.tejumCardLayout.put('balanced');
            s.tejumCardDensity.put('compact');
            s.tejumShowIP.put(true);
            s.tejumShowConnection.put(true);
            s.tejumShowUpdated.put(true);
            s.tejumShowNetwork.put(true);
            s.tejumShowSSH.put(true);
            s.tejumShowSFTP.put(true);
            s.tejumCriticalFirst.put(true);

            s.tejumShowTrends.put(true);
            s.tejumDockSize.put('medium');
            s.tejumDockTransparent.put(false);
            s.tejumDashboardOrder.put(['counts', 'resources', 'alerts']);
            s.tejumServerColors.put([]);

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
