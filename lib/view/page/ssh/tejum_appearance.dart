import 'package:material_ui/material_ui.dart';
import 'package:server_box/data/model/terminal/theme_mode.dart';
import 'package:server_box/data/res/terminal.dart';
import 'package:server_box/data/store/stores.dart';
import 'package:server_box/view/page/setting/seq/virtual_key.dart';

class TejumTerminalAppearance extends StatefulWidget {
  const TejumTerminalAppearance({super.key, this.serverId});
  final String? serverId;
  @override
  State<TejumTerminalAppearance> createState() =>
      _TejumTerminalAppearanceState();
}

class _TejumTerminalAppearanceState extends State<TejumTerminalAppearance> {
  @override
  Widget build(BuildContext context) {
    final s = Stores.setting;
    final palette = TerminalLook.themeOf(context, serverId: widget.serverId);
    final profile = TerminalLook.profile(widget.serverId);
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .8,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Terminal appearance',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const Text('Only affects terminal screens'),
            if (widget.serverId case final id?)
              ListTile(
                title: const Text('Server appearance profile'),
                subtitle: Text(
                  profile.isEmpty
                      ? 'Using global terminal settings'
                      : 'Custom appearance saved',
                ),
                trailing: PopupMenuButton<String>(
                  onSelected: (action) {
                    if (action == 'reset') {
                      TerminalLook.saveProfile(id, null);
                    } else {
                      TerminalLook.saveProfile(id, {
                        'theme': s.termTheme.fetch().name,
                        'palette': s.tejumTerminalPalette.fetch(),
                        'size': s.termFontSize.fetch(),
                        'height': s.termLineHeight.fetch(),
                      });
                    }
                    setState(() {});
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: 'save',
                      child: Text('Save global settings for this server'),
                    ),
                    const PopupMenuItem(
                      value: 'reset',
                      child: Text('Use global defaults'),
                    ),
                  ],
                ),
              ),
            if (profile.isNotEmpty)
              const Text(
                'Edit global controls below, then save them to update this server profile.',
              ),

            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: palette.background,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'user@server:~\$ uptime\nup 46 days\nuser@server:~\$ ▌',
                style: TextStyle(
                  color: palette.foreground,
                  fontFamily: 'monospace',
                  fontSize:
                      (profile['size'] as num?)?.toDouble() ??
                      s.termFontSize.fetch(),
                  height:
                      (profile['height'] as num?)?.toDouble() ??
                      s.termLineHeight.fetch(),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              children: [
                for (final mode in TerminalThemeMode.values)
                  ChoiceChip(
                    label: Text(mode.name),
                    selected: s.termTheme.fetch() == mode,
                    onSelected: (_) {
                      s.termTheme.put(mode);
                      setState(() {});
                    },
                  ),
              ],
            ),
            const Text('Dark palette'),
            Wrap(
              spacing: 6,
              children: [
                for (final name in ['navy', 'black', 'matrix', 'amber'])
                  ChoiceChip(
                    label: Text(name),
                    selected: s.tejumTerminalPalette.fetch() == name,
                    onSelected: (_) {
                      s.tejumTerminalPalette.put(name);
                      s.termTheme.put(TerminalThemeMode.dark);
                      setState(() {});
                    },
                  ),
              ],
            ),
            Text('Font size: ${s.termFontSize.fetch().toStringAsFixed(0)}'),
            Slider(
              min: 10,
              max: 24,
              divisions: 14,
              value: s.termFontSize.fetch().clamp(10.0, 24.0).toDouble(),
              onChanged: (v) {
                s.termFontSize.put(v);
                setState(() {});
              },
            ),
            Text(
              'Line spacing: ${s.termLineHeight.fetch().toStringAsFixed(1)}',
            ),
            Slider(
              min: 1,
              max: 2,
              divisions: 10,
              value: s.termLineHeight.fetch().clamp(1.0, 2.0).toDouble(),
              onChanged: (v) {
                s.termLineHeight.put(v);
                setState(() {});
              },
            ),
            const Text('Cursor style'),
            Wrap(
              spacing: 6,
              children: [
                for (final (value, label) in [
                  ('block', 'Block'),
                  ('underline', 'Underline'),
                  ('verticalBar', 'Beam'),
                ])
                  ChoiceChip(
                    label: Text(label),
                    selected: s.tejumCursor.fetch() == value,
                    onSelected: (_) {
                      s.tejumCursor.put(value);
                      setState(() {});
                    },
                  ),
              ],
            ),
            const Text('Virtual keyboard rows'),
            Wrap(
              spacing: 6,
              children: [
                for (final rows in [0, 1, 2, 3])
                  ChoiceChip(
                    label: Text(rows == 0 ? 'Automatic' : '$rows'),
                    selected: s.virtualKeyRows.fetch() == rows,
                    onSelected: (_) {
                      s.virtualKeyRows.put(rows);
                      setState(() {});
                    },
                  ),
              ],
            ),
            ListTile(
              leading: const Icon(Icons.keyboard),
              title: const Text('Reorder virtual keys'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const SSHVirtualKeySettingPage(),
                ),
              ),
            ),
            SwitchListTile(
              title: const Text('Distraction-free terminal'),
              subtitle: const Text(
                'Hide quick tools, metrics and virtual keys. Restore from the terminal menu.',
              ),
              value: s.tejumTerminalFull.fetch(),
              onChanged: (v) {
                s.tejumTerminalFull.put(v);
                setState(() {});
              },
            ),
            SwitchListTile(
              title: const Text('Quick commands and AI toolbar'),
              value: s.tejumTerminalTools.fetch(),
              onChanged: (v) {
                s.tejumTerminalTools.put(v);
                setState(() {});
              },
            ),
            SwitchListTile(
              title: const Text('Live server metrics'),
              value: s.termMetricsBar.fetch(),
              onChanged: (v) {
                s.termMetricsBar.put(v);
                setState(() {});
              },
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
  }
}
