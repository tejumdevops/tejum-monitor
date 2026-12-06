import 'package:fl_lib/fl_lib.dart';
import 'package:material_ui/material_ui.dart';
import 'package:server_box/data/model/virt/virt.dart';
import 'package:server_box/data/provider/server/reading_fmt.dart';
import 'package:server_box/view/page/server/card/tejum_dashboard.dart';
import 'package:server_box/view/page/virt/common.dart';

const virtLayouts = {
  'balanced': 'Balanced',
  'compact': 'Ultra Compact',
  'gauges': 'Circular Gauges',
  'horizontal': 'Horizontal Performance',
  'detailed': 'Detailed',
  'security': 'Security Focused',
};

double? virtPercent(int? used, int? total) =>
    used == null || total == null || total <= 0 || used < 0
    ? null
    : used / total * 100;

bool virtCritical(VirtStats? stats) => [
  stats?.cpu,
  virtPercent(stats?.memUsed, stats?.memTotal),
  virtPercent(stats?.diskUsed, stats?.diskTotal),
].any((v) => v != null && v.isFinite && v >= 95);

String virtUptime(Duration? d) => d == null || d.isNegative
    ? 'Unavailable'
    : '${d.inDays}d ${d.inHours.remainder(24)}h ${d.inMinutes.remainder(60)}m';

class TejumGuestCard extends StatelessWidget {
  const TejumGuestCard({
    super.key,
    required this.guest,
    required this.state,
    required this.stats,
    required this.samples,
    required this.layout,
    required this.stale,
    required this.selected,
    required this.onTap,
    required this.onSettings,
    required this.onStats,
    required this.onConsole,
    this.hostname,
    this.addresses = const [],
  });
  final VirtGuest guest;
  final VirtGuestState state;
  final VirtStats? stats;
  final List<VirtStats> samples;
  final String layout;
  final bool stale, selected;
  final VoidCallback onTap, onStats;
  final VoidCallback? onSettings, onConsole;
  final String? hostname;
  final List<String> addresses;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final accent = tejumServerAccent(guest.id);
    final current = state == VirtGuestState.running ? stats : null;
    final compact = layout == 'compact';
    final detailed = layout == 'detailed';
    final security = layout == 'security';
    final readings =
        <(String, IconData, Color, double?, double? Function(VirtStats))>[
          (
            'CPU',
            Icons.memory,
            const Color(0xFF3478F6),
            current?.cpu,
            (s) => s.cpu,
          ),
          (
            'RAM',
            Icons.memory_outlined,
            const Color(0xFF9254DE),
            virtPercent(current?.memUsed, current?.memTotal),
            (s) => virtPercent(s.memUsed, s.memTotal),
          ),
          (
            'Disk',
            Icons.storage,
            const Color(0xFFD99B15),
            virtPercent(current?.diskUsed, current?.diskTotal),
            (s) => virtPercent(s.diskUsed, s.diskTotal),
          ),
        ];
    Widget reading(
      (String, IconData, Color, double?, double? Function(VirtStats)) m,
    ) {
      final v = m.$4;
      final c = v != null && v >= 95
          ? colors.error
          : v != null && v >= 85
          ? const Color(0xFFD97706)
          : m.$3;
      final text = v == null || !v.isFinite ? '—' : '${v.toStringAsFixed(1)}%';
      final fraction = v == null || !v.isFinite
          ? null
          : (v / 100).clamp(0.0, 1.0).toDouble();
      final label = Text(m.$1, style: const TextStyle(fontSize: 11));
      final number = Text(
        text,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: c),
      );
      Widget meter() => fraction == null
          ? const SizedBox(height: 3)
          : LinearProgressIndicator(
              value: fraction,
              minHeight: 3,
              borderRadius: BorderRadius.circular(4),
              color: c,
              backgroundColor: c.withValues(alpha: .12),
            );
      if (layout == 'gauges') {
        return Column(
          children: [
            SizedBox(
              width: 62,
              height: 62,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (fraction != null)
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: fraction,
                        strokeWidth: 4,
                        color: c,
                        backgroundColor: c.withValues(alpha: .12),
                      ),
                    ),
                  number,
                ],
              ),
            ),
            label,
          ],
        );
      }
      if (layout == 'horizontal')
        return Row(
          children: [
            SizedBox(width: 42, child: label),
            Expanded(child: meter()),
            const SizedBox(width: 6),
            SizedBox(
              width: 52,
              child: Align(alignment: Alignment.centerRight, child: number),
            ),
          ],
        );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (!compact) ...[
                Icon(m.$2, size: 13, color: c),
                const SizedBox(width: 3),
              ],
              Expanded(child: label),
              number,
            ],
          ),
          if (!compact && !security)
            TejumTrend(
              samples: samples.map(m.$5).toList(),
              times: samples.map((s) => s.at.millisecondsSinceEpoch).toList(),
              color: c,
            ),
          const SizedBox(height: 3),
          meter(),
        ],
      );
    }

    Widget network() => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Network',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
        ),
        Text(
          '↑ ${ReadingFmt.rate(current?.netOut)}  ↓ ${ReadingFmt.rate(current?.netIn)}',
          style: const TextStyle(fontSize: 11),
        ),
        if (!compact && !security && layout != 'gauges')
          TejumTrend(
            samples: samples.map((s) => s.netOut).toList(),
            times: samples.map((s) => s.at.millisecondsSinceEpoch).toList(),
            color: const Color(0xFF0891B2),
          ),
      ],
    );
    final isCritical = virtCritical(current);
    final status = guest.template ? 'Template' : state.name;
    return Card(
      elevation: 0,
      color: selected ? colors.secondaryContainer : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: EdgeInsets.all(compact ? 8 : 11),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.view_in_ar_outlined, color: accent, size: 23),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          guest.name,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          'Hostname: ${hostname ?? "Unavailable"}',
                          style: const TextStyle(fontSize: 11),
                        ),
                        Wrap(
                          spacing: 5,
                          children: [
                            if (addresses.isEmpty)
                              const Text(
                                'IP unavailable',
                                style: TextStyle(fontSize: 11),
                              ),
                            for (final ip in addresses)
                              GestureDetector(
                                onTap: () => Pfs.copy(ip),
                                child: Text(
                                  ip,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: colors.primary,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  VirtStateDot(state),
                  const SizedBox(width: 4),
                  Text(status, style: const TextStyle(fontSize: 10)),
                  if (onSettings != null)
                    IconButton(
                      tooltip: 'VPS settings',
                      visualDensity: VisualDensity.compact,
                      iconSize: 19,
                      onPressed: onSettings,
                      icon: const Icon(Icons.settings_outlined),
                    ),
                ],
              ),
              Text(
                'ID: ${guest.vmid ?? guest.id} · ${guest.vcpu ?? "—"} vCPU · ${ReadingFmt.size(guest.memBytes?.toDouble())} allocated',
                style: TextStyle(fontSize: 11, color: colors.onSurfaceVariant),
              ),
              Text(
                'Reported uptime: ${virtUptime(state.isActive ? guest.uptime : null)}',
                style: const TextStyle(fontSize: 11),
              ),
              if (stale)
                Text(
                  'Last known data — host refresh failed',
                  style: TextStyle(color: colors.error, fontSize: 11),
                ),
              if (isCritical)
                Text(
                  'Critical resource utilization',
                  style: TextStyle(
                    color: colors.error,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              const SizedBox(height: 6),
              if (security)
                const ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.shield_outlined),
                  title: Text('Security monitoring unavailable'),
                  subtitle: Text('No guest security collector connected'),
                ),
              LayoutBuilder(
                builder: (context, cons) {
                  final cols = layout == 'horizontal'
                      ? 1
                      : layout == 'gauges' || compact
                      ? (cons.maxWidth >= 270 ? 3 : 2)
                      : cons.maxWidth >= 230
                      ? 2
                      : 1;
                  const gap = 8.0;
                  final width = (cons.maxWidth - gap * (cols - 1)) / cols;
                  return Wrap(
                    spacing: gap,
                    runSpacing: 6,
                    children: [
                      for (final m in readings)
                        SizedBox(width: width, child: reading(m)),
                      if (cols == 2 && layout != 'gauges' && !compact)
                        SizedBox(width: width, child: network()),
                    ],
                  );
                },
              ),
              if (layout == 'gauges' || compact || layout == 'horizontal')
                network(),
              if (detailed) ...[
                Text(
                  'RAM: ${ReadingFmt.size(current?.memUsed?.toDouble())} / ${ReadingFmt.size(current?.memTotal?.toDouble())}',
                  style: const TextStyle(fontSize: 11),
                ),
                Text(
                  'Disk: ${ReadingFmt.size(current?.diskUsed?.toDouble())} / ${ReadingFmt.size(current?.diskTotal?.toDouble())}',
                  style: const TextStyle(fontSize: 11),
                ),
                Text(
                  'Disk I/O: ↑ ${ReadingFmt.rate(current?.diskWrite)} ↓ ${ReadingFmt.rate(current?.diskRead)}',
                  style: const TextStyle(fontSize: 11),
                ),
                Text(
                  'Autostart: ${guest.autostart == null
                      ? "Unavailable"
                      : guest.autostart!
                      ? "Enabled"
                      : "Disabled"}',
                  style: const TextStyle(fontSize: 11),
                ),
                if (guest.node != null)
                  Text(
                    'Node: ${guest.node}',
                    style: const TextStyle(fontSize: 11),
                  ),
              ],
              const Divider(height: 12),
              Row(
                children: [
                  Icon(
                    Icons.shield_outlined,
                    size: 14,
                    color: colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: 3),
                  Expanded(
                    child: Text(
                      'Security: unverified · Backup: unknown',
                      style: TextStyle(
                        fontSize: 10,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Statistics',
                    visualDensity: VisualDensity.compact,
                    iconSize: 18,
                    onPressed: onStats,
                    icon: const Icon(Icons.show_chart),
                  ),
                  if (onConsole != null)
                    IconButton(
                      tooltip: 'Console',
                      visualDensity: VisualDensity.compact,
                      iconSize: 18,
                      onPressed: onConsole,
                      icon: const Icon(Icons.terminal),
                    ),
                ],
              ),
              if (stats != null)
                Text(
                  'Sample: ${stats!.at.toLocal()}',
                  style: TextStyle(
                    fontSize: 10,
                    color: colors.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
