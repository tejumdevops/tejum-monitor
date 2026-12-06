// ignore_for_file: invalid_use_of_protected_member

part of 'tab.dart';

extension _List on _VirtTabPageState {
  /// The list column: which host, what it has, and the way to the rest.
  ///
  /// The same column in both layouts. With one column it is the tab, which is
  /// right here: a host's guests are what the tab is opened for, and a guest
  /// is one tap further in either way.
  Widget _buildList(
    VirtHostsState hosts,
    Map<String, Spi> servers,
    String? hostId,
    bool split,
    VirtCapabilities? caps,
    bool refreshing,
  ) {
    final hostIds = hosts.hostIds;
    final at = hostId == null ? -1 : hostIds.indexOf(hostId);
    final picking = split && _showHosts;

    final bar = SwitcherBar(
      search: _search,
      searchHint: libL10n.name,
      switcher: SessionSwitcherLabel(
        name: servers[hostId]?.name ?? l10n.virtualization,
        icon: Icons.dns_outlined,
        position: at < 0 ? null : at + 1,
        total: hostIds.length,
        // The picker below this bar, where there is a column to open it in; a
        // sheet over it otherwise, which needs no `open`.
        open: picking,
        onTap: () => split
            ? setState(() => _showHosts = !_showHosts)
            : unawaited(_showHostSheet(hostId)),
      ),
      actions: [
        if (hostId != null && !picking) ...[
          BarAction(
            icon: Icons.search,
            label: libL10n.search,
            onTap: _search.start,
          ),
          BarAction(
            icon: Icons.refresh,
            label: libL10n.refresh,
            onTap: () => _refresh(hostId),
            // Where the reading is said, rather than a line under the bar:
            // the button asked for it.
            loading: refreshing,
          ),
          // In the section a new one lands in; the host's answer says whether
          // it takes one.
          if (_createLabel(caps) case final label?)
            BarAction(
              key: const ValueKey('virt:create'),
              icon: Icons.add,
              label: label,
              onTap: () => unawaited(_startCreate(hostId, split)),
            ),
        ],
      ],
    );

    final Widget body;
    if (picking) {
      body = VirtHostPicker(
        key: const ValueKey('picker'),
        selectedId: hostId,
        onSelect: _selectHost,
        onCheck: _check,
        onSetUpPve: _setUpPve,
      );
    } else if (hostId == null) {
      body = KeyedSubtree(
        key: const ValueKey('no-hosts'),
        child: _buildNoHosts(hosts),
      );
    } else {
      body = ListenBuilder(
        // Keyed by the host, which is what the switcher above reads to tell
        // one host's list from another's — the `_VirtHostColumn` inside is
        // rebuilt in place by the search, so it cannot say that itself.
        key: ValueKey('host:$hostId'),
        listenable: _search,
        builder: () => _VirtHostColumn(
          serverId: hostId,
          needle: _search.needle,
          section: _section,
          onSection: _selectSection,
          selectedId: split ? _openId : null,
          onOpen: (id) => _openResource(hostId, id, split),
        ),
      );
    }

    return Scaffold(
      appBar: bar,
      // Crossed rather than cut, so the bar above does not look like it was
      // pointing at one host's guests and now, between two frames, at
      // another's.
      body: SwapSwitcher(child: body),
    );
  }

  /// What the add button makes in the section on screen, as the design
  /// names it; null where the host makes none.
  String? _createLabel(VirtCapabilities? caps) {
    if (caps == null) return null;
    // PVE's pending network configuration is the mark of its words: a
    // storage is added, a network is a Linux bridge.
    final pve = caps.networkApply;
    return switch (_section) {
      VirtSection.guests when caps.create =>
        caps.lxc ? l10n.virtCreateGuest : l10n.virtCreateVm,
      VirtSection.storage when caps.storageEdit && caps.poolTypes.isNotEmpty =>
        pve ? l10n.virtStorageAdd : l10n.virtPoolNew,
      VirtSection.network
          when caps.networkEdit && caps.networkModes.isNotEmpty =>
        pve ? l10n.virtNetNewBridge : l10n.virtNetNew,
      VirtSection.backup when caps.backupJobs => l10n.virtBackupJobNew,
      _ => null,
    };
  }

  /// No server is a host yet — or none has answered yet.
  Widget _buildNoHosts(VirtHostsState hosts) {
    final probing = hosts.probes.values.any(
      (p) => p.status == VirtProbeStatus.probing,
    );
    return Column(
      children: [
        if (probing) const ProgressLine(),
        Expanded(
          child: EmptyPane(
            icon: Icons.view_in_ar_outlined,
            title: l10n.virtNoHosts,
            label: l10n.virtNoHostsTip,
            action: Btn.text(
              text: l10n.virtCheckAll,
              onTap: probing
                  ? null
                  : () => unawaited(
                      ref.read(virtHostsProvider.notifier).refresh(),
                    ),
            ),
          ),
        ),
      ],
    );
  }
}

/// One host's column under the bar: its sections, its failure if it has one,
/// and its guests grouped by state — or its pools or networks.
class _VirtHostColumn extends ConsumerWidget {
  const _VirtHostColumn({
    required this.serverId,
    required this.needle,
    required this.section,
    required this.onSection,
    required this.selectedId,
    required this.onOpen,
  });

  final String serverId;
  final String needle;
  final VirtSection section;
  final ValueChanged<VirtSection> onSection;

  /// What is open beside the list, in [section].
  final String? selectedId;
  final ValueChanged<String> onOpen;

  /// Headed groups, in the order a reader wants them: what is running, what
  /// is on its way somewhere, what is paused, what is off.
  static const _groupOrder = [
    VirtGuestState.running,
    VirtGuestState.starting,
    VirtGuestState.stopping,
    VirtGuestState.rebooting,
    VirtGuestState.migrating,
    VirtGuestState.backup,
    VirtGuestState.paused,
    VirtGuestState.stopped,
    VirtGuestState.unknown,
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(virtHostProvider(serverId));
    final data = st.data;

    final caps = data?.capabilities;
    // The page keeps [section] to what the host has; until the host has
    // answered, the guests — which every host has — are what is loading.
    final shownSection = caps == null ? VirtSection.guests : section;
    final Widget body = switch (shownSection) {
      VirtSection.storage => VirtPoolList(
        serverId: serverId,
        needle: needle,
        selectedId: selectedId,
        onOpen: onOpen,
      ),
      VirtSection.network => VirtNetworkList(
        serverId: serverId,
        needle: needle,
        selectedId: selectedId,
        onOpen: onOpen,
      ),
      VirtSection.backup => VirtBackupJobList(
        serverId: serverId,
        needle: needle,
        selectedId: selectedId,
        onOpen: onOpen,
      ),
      VirtSection.guests => _buildGuestList(context, ref, st),
    };

    // The reading is the refresh button's to show (`BarAction.loading`), and
    // a guest's power action or snapshot is its own row's.
    return Column(
      children: [
        _buildSections(caps, shownSection),
        Expanded(child: body),
      ],
    );
  }

  Widget _buildGuestList(
    BuildContext context,
    WidgetRef ref,
    VirtHostState st,
  ) {
    final data = st.data;
    final err = st.error;
    return RefreshIndicator(
      onRefresh: () => _onRefresh(ref),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(9, 5, 9, 17),
        children: [
          if (err != null) VirtHostErrCard(serverId: serverId, err: err),
          if (data?.host.pveUntested ?? false)
            _UntestedNotice(version: data!.host.version!),
          if (data == null && err == null)
            const Padding(
              padding: EdgeInsets.all(27),
              child: Center(child: SizedLoading.medium),
            ),
          if (data != null)
            ListenableBuilder(
              listenable: Listenable.merge([
                Stores.setting.tejumVpsLayout.listenable(),
                Stores.setting.tejumVpsFilter.listenable(),
                Stores.setting.tejumVpsSort.listenable(),
              ]),
              builder: (context, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _buildGuests(context, st, data),
              ),
            ),
        ],
      ),
    );
  }

  /// A pull asks the host again and the connected servers again: the host
  /// for its guests, the rest because a server that just got virsh is a
  /// reason to pull. Only the connected ones, since a pull is about this host
  /// and must not open servers the user keeps closed — "Check all" does that.
  /// Only the first is waited on, since the second talks to many servers.
  Future<void> _onRefresh(WidgetRef ref) async {
    unawaited(
      ref.read(virtHostsProvider.notifier).refresh(onlyConnected: true),
    );
    await ref.read(virtHostProvider(serverId).notifier).refresh();
  }

  /// Guests, and storage and network where the host has them. Until the
  /// host has answered, only the guests.
  Widget _buildSections(VirtCapabilities? caps, VirtSection shown) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(9, 3, 9, 0),
      child: SegmentedTabs<VirtSection>(
        expand: true,
        selected: shown,
        onSelected: onSection,
        segments: [
          SegmentedTab(
            value: VirtSection.guests,
            icon: VirtSection.guests.icon,
            // Containers included where the host has them: one short word
            // for the section, as the design names it.
            label: l10n.virtGuests,
          ),
          if (caps?.storage ?? false)
            SegmentedTab(
              value: VirtSection.storage,
              icon: VirtSection.storage.icon,
              label: libL10n.storage,
            ),
          if (caps?.network ?? false)
            SegmentedTab(
              value: VirtSection.network,
              icon: VirtSection.network.icon,
              label: libL10n.network,
            ),
          if (caps?.backupJobs ?? false)
            SegmentedTab(
              value: VirtSection.backup,
              icon: VirtSection.backup.icon,
              label: l10n.virtBackupJobs,
            ),
        ],
      ),
    );
  }

  List<Widget> _buildGuests(
    BuildContext context,
    VirtHostState st,
    VirtSnapshot data,
  ) {
    if (data.guests.isEmpty) return [CenterGreyTitle(l10n.virtNoGuests)];
    final prefs = Stores.setting;
    final filter = prefs.tejumVpsFilter.fetch();
    final shown = [
      for (final g in data.guests)
        if ((needle.isEmpty ||
                g.name.toLowerCase().contains(needle) ||
                g.id.toLowerCase().contains(needle) ||
                '${g.vmid ?? ''}'.contains(needle)) &&
            (filter == 'all' ||
                (filter == 'critical'
                    ? virtCritical(st.statsOf(g.id))
                    : st.displayState(g).name == filter)))
          g,
    ];
    final sort = prefs.tejumVpsSort.fetch();
    shown.sort((a, b) {
      final x = st.statsOf(a.id);
      final y = st.statsOf(b.id);
      return switch (sort) {
        'cpu' => (y?.cpu ?? -1).compareTo(x?.cpu ?? -1),
        'ram' => (virtPercent(y?.memUsed, y?.memTotal) ?? -1).compareTo(
          virtPercent(x?.memUsed, x?.memTotal) ?? -1,
        ),
        'uptime' => (b.uptime?.inSeconds ?? -1).compareTo(
          a.uptime?.inSeconds ?? -1,
        ),
        'health' => (virtCritical(y) ? 1 : 0).compareTo(
          virtCritical(x) ? 1 : 0,
        ),
        _ => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      };
    });
    final templates = [
      for (final g in shown)
        if (g.template) g,
    ];
    final groups = <VirtGuestState, List<VirtGuest>>{};
    for (final g in shown) {
      if (g.template) continue;
      groups.putIfAbsent(st.displayState(g), () => []).add(g);
    }

    Widget row(VirtGuest g) => TejumGuestCard(
      key: ValueKey('guest:${g.id}'),
      guest: g,
      state: st.displayState(g),
      stats: st.statsOf(g.id),
      samples: st.samples[g.id] ?? const [],
      layout: prefs.tejumVpsLayout.fetch(),
      stale: st.error != null,
      selected: g.id == selectedId,
      onTap: () => onOpen(g.id),
      onSettings: data.capabilities.hardware
          ? () => VirtGuestPage.route.go(
              context,
              VirtGuestArgs(
                serverId: serverId,
                guestId: g.id,
                initialView: VirtGuestViewKind.settings,
              ),
            )
          : null,
      onStats: () => VirtGuestPage.route.go(
        context,
        VirtGuestArgs(serverId: serverId, guestId: g.id),
      ),
      onConsole: g.template
          ? null
          : () => VirtGuestPage.route.go(
              context,
              VirtGuestArgs(
                serverId: serverId,
                guestId: g.id,
                initialView: VirtGuestViewKind.console,
              ),
            ),
    );

    return [
      if (needle.isEmpty) _Allocation(st: st, data: data),
      Wrap(
        spacing: 6,
        children: [
          PopupMenuButton<String>(
            tooltip: 'VPS layout',
            initialValue: prefs.tejumVpsLayout.fetch(),
            onSelected: (v) => prefs.tejumVpsLayout.put(v),
            itemBuilder: (_) => [
              for (final e in virtLayouts.entries)
                PopupMenuItem(value: e.key, child: Text(e.value)),
            ],
            child: Chip(
              label: Text(
                virtLayouts[prefs.tejumVpsLayout.fetch()] ?? 'Balanced',
              ),
              avatar: const Icon(Icons.dashboard_outlined, size: 16),
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Filter VPS',
            initialValue: filter,
            onSelected: (v) => prefs.tejumVpsFilter.put(v),
            itemBuilder: (_) => [
              for (final v in [
                'all',
                'running',
                'stopped',
                'paused',
                'critical',
              ])
                PopupMenuItem(value: v, child: Text(v)),
            ],
            child: Chip(
              label: Text(filter),
              avatar: const Icon(Icons.filter_list, size: 16),
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Sort VPS',
            initialValue: sort,
            onSelected: (v) => prefs.tejumVpsSort.put(v),
            itemBuilder: (_) => [
              for (final v in ['name', 'cpu', 'ram', 'uptime', 'health'])
                PopupMenuItem(value: v, child: Text(v)),
            ],
            child: Chip(
              label: Text(sort),
              avatar: const Icon(Icons.sort, size: 16),
            ),
          ),
        ],
      ),
      if (shown.isEmpty) CenterGreyTitle(libL10n.empty),
      for (final state in _groupOrder)
        if (groups[state] case final list?) ...[
          SideBarSection('${state.label} · ${list.length}'),
          for (final g in list) row(g),
        ],
      if (templates.isNotEmpty) ...[
        SideBarSection('${l10n.virtTemplate} · ${templates.length}'),
        for (final g in templates) row(g),
      ],
    ];
  }
}

/// A PVE release older than the ones this app was tested on
/// (`VirtHost.pveUntested`). A notice beside the guests, not a failure: the
/// host works, and the user decides.
class _UntestedNotice extends StatelessWidget {
  const _UntestedNotice({required this.version});

  final String version;

  @override
  Widget build(BuildContext context) {
    return CardX(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(17, 11, 17, 11),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.info_outline, size: 18, color: StatePalette.warn),
            UIs.width7,
            Expanded(
              child: Text(
                'PVE $version\n${l10n.pveVersionLow}',
                style: UIs.text12,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// What the running guests hold of the host: vCPUs and memory, against what
/// the host has where it says.
class _Allocation extends StatelessWidget {
  const _Allocation({required this.st, required this.data});

  final VirtHostState st;
  final VirtSnapshot data;

  @override
  Widget build(BuildContext context) {
    final guests = [
      for (final g in data.guests)
        if (!g.template) g,
    ];
    final active = [
      for (final g in guests)
        if (st.displayState(g).isActive) g,
    ];
    final running = guests
        .where((g) => st.displayState(g) == VirtGuestState.running)
        .length;
    var vcpu = 0;
    var mem = 0;
    for (final g in active) {
      vcpu += g.vcpu ?? 0;
      mem += g.memBytes ?? 0;
    }
    // Only where every node says: a sum over nodes that left some out is a
    // capacity smaller than the host's, and the bar would overstate the load.
    final nodes = data.host.nodes;
    int? sum(int? Function(VirtNode) of) {
      if (nodes.isEmpty) return null;
      var total = 0;
      for (final n in nodes) {
        final v = of(n);
        if (v == null || v <= 0) return null;
        total += v;
      }
      return total;
    }

    final cpuCap = sum((n) => n.maxCpu);
    final memCap = sum((n) => n.memTotal);

    Widget meter(String k, String v, double? frac) => Padding(
      padding: const EdgeInsets.only(top: 7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(k, style: UIs.text12Grey),
              UIs.width7,
              Expanded(
                child: Text(
                  v,
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ],
          ),
          if (frac != null) ...[
            const SizedBox(height: 5),
            ProgressLine(value: frac.clamp(0, 1)),
          ],
        ],
      ),
    );

    return CardX(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(17, 11, 17, 13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Wraps rather than squeezes: the list column is as narrow as
            // 160 points, and neither half reads when cut.
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: 7,
              children: [
                Text(l10n.virtAllocated, style: UIs.text13Bold),
                Text(
                  l10n.virtRunningCount(running, guests.length),
                  style: UIs.text12Grey,
                ),
              ],
            ),
            meter(
              'vCPU',
              cpuCap == null ? '$vcpu' : '$vcpu / $cpuCap',
              cpuCap == null ? null : vcpu / cpuCap,
            ),
            meter(
              libL10n.memory,
              memCap == null
                  ? mem.bytes2Str
                  : '${mem.bytes2Str} / ${memCap.bytes2Str}',
              memCap == null ? null : mem / memCap,
            ),
          ],
        ),
      ),
    );
  }
}
