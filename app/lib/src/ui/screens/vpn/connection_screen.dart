import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_strings.dart';
import '../../../models/vpn_status.dart';
import '../../../services/vpn_platform.dart';
import '../../../state/server_store.dart';
import '../../../state/vpn_store.dart';
import '../../../theme/kitsune_theme.dart';
import '../../../theme/palette.dart';
import '../../vpn_format.dart';
import '../../widgets/common.dart';
import '../../widgets/vpn_widgets.dart';
import 'usage_screen.dart';
import 'vpn_screen.dart';

/// Details of the current session: speed graph, totals, addresses and what Swap has done.
class ConnectionScreen extends StatelessWidget {
  const ConnectionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final store = VpnScope.of(context);
    final status = store.status;
    final profile = store.active;
    final since = status.since;
    final latency = status.latency[profile?.id];
    final reveal = StoreScope.of(context).revealAddresses;
    final events = [
      for (final event in status.events.reversed)
        if (eventText(s, event, store.byId(event.profileId)) case final text?) (event.time, text),
    ];
    final reserves = [
      for (final MapEntry(:key, :value) in status.latency.entries)
        if (key != profile?.id) '${store.byId(key)?.name ?? key} · ${s.vpn.milliseconds(value)}',
    ];

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          children: [
            ScreenHeader(
              title: s.vpn.connection,
              trailing: StatusPill(
                label: phaseText(s, status.phase),
                tone: status.isConnected ? Tone.success : Tone.warning,
              ),
            ),
            const SizedBox(height: 16),
            KCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('↓ ${formatSpeed(s, status.down)}', style: TextStyles.headline),
                            Text('↑ ${formatSpeed(s, status.up)}', style: TextStyles.mono),
                          ],
                        ),
                      ),
                      if (since != null) Text(formatDuration(DateTime.now().difference(since)), style: TextStyles.mono),
                    ],
                  ),
                  const SizedBox(height: 14),
                  SpeedGraph(samples: store.history),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: MetricTile(label: s.vpn.downloaded, value: formatBytes(s, status.downTotal)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: MetricTile(label: s.vpn.uploaded, value: formatBytes(s, status.upTotal)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: MetricTile(label: s.vpn.ads, value: '${status.ads}'),
                ),
              ],
            ),
            const SizedBox(height: 14),
            RowGroup(
              children: [
                _Detail(
                  s.vpn.server,
                  [profile?.name ?? '—', if (latency != null) s.vpn.milliseconds(latency)].join(' · '),
                ),
                _Detail(s.vpn.protocol, profile?.summary ?? '—'),
                if (profile?.text('serverName').isNotEmpty == true)
                  _Detail(s.vpn.looksLike, profile!.text('serverName')),
                _Detail(
                  s.vpn.yourAddress,
                  status.address.isEmpty ? '—' : maskAddress(status.address, reveal: reveal),
                  onTap: StoreScope.read(context).toggleAddresses,
                ),
                _Detail(s.vpn.dns, s.vpn.dnsInTunnel),
                if (store.settings.swap)
                  _Detail(s.vpn.reserve, reserves.isEmpty ? s.vpn.noReserve : reserves.join('\n')),
              ],
            ),
            if (events.isNotEmpty) ...[
              SectionLabel(s.vpn.whatHappened),
              const SizedBox(height: 8),
              KCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (time, text) in events)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(formatClock(time), style: TextStyles.mono.copyWith(fontSize: 12)),
                            const SizedBox(width: 12),
                            Expanded(child: Text(text, style: TextStyles.body.copyWith(fontSize: 13))),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            if (status.onReserve && store.primary != null) ...[
              OutlinedButton(
                onPressed: () => unawaited(_returnToPrimary(store)),
                child: Text(s.vpn.returnTo(store.primary!.name), overflow: TextOverflow.ellipsis),
              ),
              const SizedBox(height: 10),
            ],
            OutlinedButton(onPressed: () => openScreen(context, const UsageScreen()), child: Text(s.vpn.usage)),
            const SizedBox(height: 10),
            if (status.phase != VpnPhase.off)
              FilledButton(onPressed: () => unawaited(toggleVpn(context)), child: Text(s.vpn.disconnect)),
          ],
        ),
      ),
    );
  }

  Future<void> _returnToPrimary(VpnStore store) async {
    try {
      await store.platform.select(store.primary!.id);
    } on VpnException {
      return;
    }
  }
}

/// Formats the time of day as hh:mm:ss.
String formatClock(DateTime time) =>
    [time.hour, time.minute, time.second].map((n) => n.toString().padLeft(2, '0')).join(':');

class _Detail extends StatelessWidget {
  const _Detail(this.label, this.value, {this.onTap});

  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyles.caption.copyWith(fontSize: 13)),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(fontSize: 14, height: 1.4, color: Palette.text),
            ),
          ),
        ],
      ),
    ),
  );
}
