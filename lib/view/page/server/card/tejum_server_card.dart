import 'dart:io';

import 'package:fl_lib/fl_lib.dart';
import 'package:material_ui/material_ui.dart';
import 'package:server_box/core/utils/private_address.dart';
import 'package:server_box/data/model/server/server.dart';
import 'package:server_box/data/model/server/server_private_info.dart';
import 'package:server_box/data/model/server/capabilities.dart';
import 'package:server_box/data/provider/server/metric.dart';
import 'package:server_box/data/provider/server/single.dart';
import 'package:server_box/data/store/stores.dart';
import 'package:server_box/data/terminal/terminal_source.dart';
import 'package:server_box/view/page/ssh/page/args.dart';
import 'package:server_box/view/page/ssh/page/page.dart';
import 'package:server_box/view/page/storage/sftp.dart';
import 'package:server_box/view/page/storage/server_file.dart';

import 'tejum_dashboard.dart';

int tejumSeverity(ServerState srv) {
  if (srv.conn == ServerConn.failed || srv.conn == ServerConn.disconnected)
    return 2;
  if (srv.conn != ServerConn.finished) return 0;
  final values = serverCardReadings(srv).all
      .where(
        (m) => const [
          ServerMetricKind.cpu,
          ServerMetricKind.mem,
          ServerMetricKind.disk,
          ServerMetricKind.swap,
        ].contains(m.kind),
      )
      .map((m) => m.percent ?? 0);
  if (values.any((v) => v >= .95)) return 2;
  if (values.any((v) => v >= .85) || serverStaleSince(srv) != null) return 1;
  return 0;
}

String? tejumCardAddress(ServerState srv) {
  final configured = InternetAddress.tryParse(srv.spi.sshOn?.ip ?? '');
  if (configured != null &&
      !configured.isLoopback &&
      !isPrivateAddress(configured))
    return configured.address;
  final reported = srv.status.ips
      .map((s) => InternetAddress.tryParse(s.split('/').first.trim()))
      .whereType<InternetAddress>()
      .where((a) => !a.isLoopback)
      .toList();
  for (final a in reported) {
    if (!isPrivateAddress(a)) return a.address;
  }
  if (configured != null && !configured.isLoopback) return configured.address;
  if (reported.isNotEmpty) return reported.first.address;
  final endpoint = Uri.tryParse(srv.spi.monitorOn?.addr ?? '')?.host ?? '';
  final ip = InternetAddress.tryParse(endpoint);
  if (ip != null && !ip.isLoopback) return ip.address;
  return null;
}

class TejumServerCard extends StatelessWidget {
  const TejumServerCard({
    super.key,
    required this.srv,
    required this.onTap,
    this.onLongPress,
  });
  final ServerState srv;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  Color metricColor(BuildContext context, ServerMetric m) {
    if ((m.percent ?? 0) >= .95) return Theme.of(context).colorScheme.error;
    if ((m.percent ?? 0) >= .85) return const Color(0xFFD97706);
    return switch (m.kind) {
      ServerMetricKind.cpu => const Color(0xFF3478F6),
      ServerMetricKind.mem => const Color(0xFF9254DE),
      ServerMetricKind.swap => const Color(0xFF0D9488),
      _ => const Color(0xFFD99B15),
    };
  }

  String metricLabel(ServerMetric m) =>
      m.kind == ServerMetricKind.mem ? 'RAM' : m.label;
  Widget bar(BuildContext context, ServerMetric m) => LinearProgressIndicator(
    value: m.percent?.clamp(0.0, 1.0).toDouble() ?? 0,
    minHeight: 3,
    borderRadius: BorderRadius.circular(4),
    color: metricColor(context, m),
    backgroundColor: metricColor(context, m).withValues(alpha: .12),
  );
  Widget value(BuildContext context, ServerMetric m) => Text(
    m.value,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      fontWeight: FontWeight.w700,
      fontSize: 12,
      color: (m.percent ?? 0) >= .85 ? metricColor(context, m) : null,
    ),
  );
  Widget metric(BuildContext context, ServerMetric m, String layout) {
    final c = metricColor(context, m);
    if (layout == 'gauges' && m.percent != null) {
      return Column(
        children: [
          SizedBox(
            width: 58,
            height: 58,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox.expand(
                  child: CircularProgressIndicator(
                    value: m.percent!.clamp(0.0, 1.0).toDouble(),
                    color: c,
                    strokeWidth: 4,
                    backgroundColor: c.withValues(alpha: .12),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(6),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: value(context, m),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            metricLabel(m),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11),
          ),
        ],
      );
    }
    if (layout == 'horizontal') {
      return Row(
        children: [
          Icon(m.icon, size: 14, color: c),
          const SizedBox(width: 5),
          SizedBox(
            width: 45,
            child: Text(
              metricLabel(m),
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
              style: const TextStyle(fontSize: 11),
            ),
          ),
          Expanded(
            child: m.percent == null
                ? const SizedBox.shrink()
                : bar(context, m),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 65,
            child: Align(
              alignment: Alignment.centerRight,
              child: value(context, m),
            ),
          ),
        ],
      );
    }
    if (layout == 'compact' || layout == 'minimal' || layout == 'gauges') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            metricLabel(m),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11),
          ),
          value(context, m),
          if (layout == 'compact' && m.percent != null) ...[
            const SizedBox(height: 3),
            bar(context, m),
          ],
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(m.icon, size: 14, color: c),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                metricLabel(m),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12),
              ),
            ),
            const SizedBox(width: 3),
            Flexible(child: value(context, m)),
          ],
        ),
        if (Stores.setting.tejumShowTrends.fetch())
          TejumTrend(samples: m.samples, times: m.times, color: c),
        if (m.percent != null) ...[const SizedBox(height: 3), bar(context, m)],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = Stores.setting;
    final layout = s.tejumCardLayout.fetch();
    final density = s.tejumCardDensity.fetch();
    final padding = density == 'spacious'
        ? 16.0
        : density == 'normal'
        ? 12.0
        : 8.0;
    final gap = density == 'spacious'
        ? 12.0
        : density == 'normal'
        ? 8.0
        : 5.0;
    final accent = tejumServerAccent(srv.spi.id);
    final colors = Theme.of(context).colorScheme;
    final severity = tejumSeverity(srv);
    final statusColor = severity == 2
        ? colors.error
        : severity == 1
        ? const Color(0xFFD97706)
        : const Color(0xFF16865B);
    final status = severity == 2
        ? 'Critical'
        : severity == 1
        ? 'Warning'
        : 'Healthy';
    final addr = s.tejumShowIP.fetch() ? tejumCardAddress(srv) : null;
    final readings = serverCardReadings(srv).all;
    final metrics = [
      for (final name in s.tejumMetrics.fetch())
        ...readings.where(
          (m) => m.kind.name == name && m.kind != ServerMetricKind.netSpeed,
        ),
    ];
    final network = readings
        .where((m) => m.kind == ServerMetricKind.netSpeed)
        .firstOrNull;
    final showNet =
        s.tejumShowNetwork.fetch() &&
        s.tejumMetrics.fetch().contains('netSpeed');
    final caps = ServerCapabilities.ofSpi(srv.spi, granted: srv.agentAccess);
    final ssh = s.tejumShowSSH.fetch() && caps.shell;
    final files = s.tejumShowSFTP.fetch() && caps.files;
    final last = srv.status.history.time.lastOrNull;
    final updated = last == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(last).toLocal();
    final stamp = updated == null
        ? 'No sample'
        : '${updated.hour.toString().padLeft(2, '0')}:${updated.minute.toString().padLeft(2, '0')}:${updated.second.toString().padLeft(2, '0')}';
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      elevation: 0,
      color: s.tejumCardStyle.fetch() == 'tinted'
          ? Color.alphaBlend(accent.withValues(alpha: .08), colors.surface)
          : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: .5)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: EdgeInsets.all(padding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: .14),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(Icons.dns_outlined, color: accent, size: 18),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 5,
                          runSpacing: 1,
                          children: [
                            Text(
                              srv.spi.name,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if (addr != null)
                              GestureDetector(
                                onTap: () => Pfs.copy(addr),
                                child: Tooltip(
                                  message: 'Copy IP address',
                                  child: Text(
                                    addr,
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        if (s.tejumShowConnection.fetch() ||
                            s.tejumShowUpdated.fetch())
                          Text(
                            [
                              if (s.tejumShowConnection.fetch()) 'Online',
                              if (s.tejumShowUpdated.fetch()) 'Updated $stamp',
                            ].join(' · '),
                            style: TextStyle(
                              fontSize: 10,
                              color: colors.onSurfaceVariant,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                  ),
                  if (s.tejumShowConnection.fetch()) ...[
                    Icon(Icons.circle, size: 7, color: statusColor),
                    const SizedBox(width: 3),
                    Text(
                      status,
                      style: TextStyle(fontSize: 10, color: statusColor),
                    ),
                  ],
                  const Icon(Icons.chevron_right, size: 18),
                ],
              ),
              SizedBox(height: gap),
              LayoutBuilder(
                builder: (context, cons) {
                  final cols = layout == 'horizontal'
                      ? 1
                      : layout == 'balanced'
                      ? (cons.maxWidth >= 250 ? 2 : 1)
                      : (cons.maxWidth >= 280 ? 4 : 2);
                  const spacing = 10.0;
                  final width = (cons.maxWidth - spacing * (cols - 1)) / cols;
                  return Wrap(
                    spacing: spacing,
                    runSpacing: gap,
                    children: [
                      for (final m in metrics)
                        SizedBox(
                          width: width,
                          child: metric(context, m, layout),
                        ),
                    ],
                  );
                },
              ),
              if (showNet || ssh || files) ...[
                SizedBox(height: gap),
                const Divider(height: 1),
                Row(
                  children: [
                    if (showNet)
                      Expanded(
                        child: Text(
                          network?.note ?? '↑ — · ↓ —',
                          style: const TextStyle(fontSize: 11),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      )
                    else
                      const Spacer(),
                    if (ssh)
                      IconButton(
                        tooltip: 'Open terminal',
                        visualDensity: VisualDensity.compact,
                        iconSize: 18,
                        onPressed: () =>
                            Navigator.of(context, rootNavigator: true).push(
                              MaterialPageRoute(
                                builder: (_) => SSHPage(
                                  args: SshPageArgs(
                                    source: ServerSource(srv.spi),
                                  ),
                                ),
                              ),
                            ),
                        icon: const Icon(Icons.terminal),
                      ),
                    if (files)
                      IconButton(
                        tooltip: 'Open files',
                        visualDensity: VisualDensity.compact,
                        iconSize: 18,
                        onPressed: () =>
                            Navigator.of(context, rootNavigator: true).push(
                              MaterialPageRoute(
                                builder: (_) => ServerFilePage(
                                  args: SftpPageArgs(spi: srv.spi),
                                ),
                              ),
                            ),
                        icon: const Icon(Icons.folder_outlined),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
