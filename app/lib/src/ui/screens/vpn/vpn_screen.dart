import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_strings.dart';
import '../../../models/server.dart';
import '../../../models/vpn_settings.dart';
import '../../../models/vpn_status.dart';
import '../../../services/vpn_platform.dart';
import '../../../state/server_store.dart';
import '../../../state/vpn_store.dart';
import '../../../theme/kitsune_theme.dart';
import '../../../theme/palette.dart';
import '../../vpn_format.dart';
import '../../widgets/common.dart';
import '../../widgets/diagnostics.dart';
import '../../widgets/visuals.dart';
import '../../widgets/vpn_widgets.dart';
import '../home_screen.dart';
import 'connection_screen.dart';
import 'import_screen.dart';
import 'routing_screen.dart';

/// Main tab: the connect button, the current server and the speed.
class VpnScreen extends StatelessWidget {
  const VpnScreen({super.key, required this.onChangeServer});

  final VoidCallback onChangeServer;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final store = VpnScope.of(context);
    final status = store.status;
    final unfinished = store.primary == null ? unfinishedServer(StoreScope.of(context).servers) : null;
    void openDetails() => openScreen(context, const ConnectionScreen());

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        children: [
          Row(
            children: [
              const KitsuneLogo(size: 40),
              const SizedBox(width: 12),
              Expanded(child: Text(s.appName, style: TextStyles.title.copyWith(fontSize: 20))),
              if (status.isOn)
                FramedIconButton(icon: Icons.insights_outlined, tooltip: s.vpn.connection, onPressed: openDetails),
            ],
          ),
          const SizedBox(height: 18),
          _ServerCard(unfinished: unfinished, onTap: onChangeServer),
          if (status.onReserve) ...[
            const SizedBox(height: 10),
            InfoBanner(icon: Icons.swap_horiz, tone: Tone.warning, text: s.vpn.onReserve(store.primary?.name ?? '')),
          ],
          const SizedBox(height: 18),
          Center(
            child: ConnectButton(
              phase: status.phase,
              icon: unfinished == null ? Icons.power_settings_new : Icons.download_outlined,
              label: switch (status.phase) {
                VpnPhase.off when unfinished != null => s.vpn.finishSetup,
                VpnPhase.off => s.vpn.connect,
                VpnPhase.connecting => s.cancel,
                _ => s.vpn.disconnect,
              },
              onPressed: () => unawaited(toggleVpn(context)),
            ),
          ),
          const SizedBox(height: 18),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: status.isOn ? openDetails : null,
            child: Column(
              children: [
                Text(
                  phaseText(s, status.phase),
                  textAlign: TextAlign.center,
                  style: TextStyles.headline.copyWith(
                    fontSize: 26,
                    color: switch (status.phase) {
                      VpnPhase.connected => Palette.successText,
                      VpnPhase.failed => Palette.dangerText,
                      VpnPhase.offline || VpnPhase.reconnecting => Palette.warningText,
                      _ => Palette.text,
                    },
                  ),
                ),
                const SizedBox(height: 6),
                _Substatus(status: status, needsSetup: unfinished != null),
              ],
            ),
          ),
          const SizedBox(height: 18),
          GestureDetector(
            onTap: status.isOn ? openDetails : null,
            child: Row(
              children: [
                Expanded(
                  child: MetricTile(label: s.vpn.download, value: status.isOn ? formatSpeed(s, status.down) : '—'),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: MetricTile(label: s.vpn.upload, value: status.isOn ? formatSpeed(s, status.up) : '—'),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: MetricTile(label: s.vpn.ads, value: status.isOn ? '${status.ads}' : '—'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          RowGroup(
            children: [
              SettingRow(
                title: s.vpn.modeTitle(modeName(s, store.settings.mode)),
                subtitle: modeSummary(s, store.settings),
                trailing: const Icon(Icons.chevron_right, size: 18, color: Palette.textMuted),
                onTap: () => openScreen(context, const RoutingScreen()),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

String modeName(AppStrings s, RoutingMode mode) => switch (mode) {
  RoutingMode.smart => s.vpn.modeSmart,
  RoutingMode.all => s.vpn.modeAll,
  RoutingMode.apps => s.vpn.modeApps,
};

/// Describes in one line what goes past the VPN.
String modeSummary(AppStrings s, VpnSettings settings) => switch (settings.mode) {
  RoutingMode.smart when settings.bypassApps.isEmpty => s.vpn.modeSmartText,
  RoutingMode.all when settings.bypassApps.isEmpty => s.vpn.everythingSummary,
  RoutingMode.smart => s.vpn.smartSummary(settings.bypassApps.length),
  RoutingMode.all => s.vpn.allSummary(settings.bypassApps.length),
  RoutingMode.apps => s.vpn.appsSummary(settings.selectedApps.length),
};

/// Own server whose installation is still to be finished, one in progress first.
Server? unfinishedServer(List<Server> servers) {
  final unfinished = servers.where((server) => server.status != ServerStatus.ready);
  return unfinished.where((server) => server.status == ServerStatus.installing).firstOrNull ?? unfinished.firstOrNull;
}

/// Turns the VPN on or off, explaining the permission before Android asks for it.
Future<void> toggleVpn(BuildContext context) async {
  final store = VpnScope.read(context);
  if (store.primary == null) {
    final unfinished = unfinishedServer(StoreScope.read(context).servers);
    unfinished == null ? openScreen(context, const ImportScreen()) : continueSetup(context, unfinished);
    return;
  }
  try {
    if (store.status.isOn) {
      await store.disconnect();
    } else if (!await store.connect() && context.mounted) {
      showError(context, const VpnException('not_prepared'));
    }
  } on VpnException catch (e) {
    if (context.mounted) showError(context, e);
  }
}

class _ServerCard extends StatelessWidget {
  const _ServerCard({required this.unfinished, required this.onTap});

  final Server? unfinished;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final store = VpnScope.of(context);
    final profile = store.active;
    final server = unfinished;
    final latency = store.status.latency[profile?.id] ?? profile?.latency;
    final country = store.status.isConnected ? store.status.country : '';
    return Material(
      color: Palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Palette.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: server == null ? onTap : () => continueSetup(context, server),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: Palette.plum, borderRadius: BorderRadius.circular(12)),
                child: country.isEmpty
                    ? const Icon(Icons.dns_outlined, size: 18, color: Palette.accentSoft)
                    : Text(country, style: TextStyles.mono.copyWith(fontSize: 12, color: Palette.accentSoft)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile?.name ?? server?.displayName ?? s.vpn.noProfiles,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Palette.text),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      profile == null
                          ? (server == null ? s.vpn.noProfilesHint : s.statusNotInstalled)
                          : [
                              if (latency != null && latency > 0) s.vpn.milliseconds(latency),
                              profile.summary,
                            ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyles.caption,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (server == null) Text(profile == null ? s.vpn.add : s.vpn.change, style: TextStyles.caption),
              const Icon(Icons.chevron_right, size: 18, color: Palette.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Line under the phase: the timer and the address, or what is going on.
class _Substatus extends StatelessWidget {
  const _Substatus({required this.status, required this.needsSetup});

  final VpnStatus status;
  final bool needsSetup;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final since = status.since;
    final error = status.error;
    final text = switch (status.phase) {
      _ when error != null => vpnErrorText(s, error),
      VpnPhase.off => needsSetup ? s.vpn.setupNeeded : s.vpn.offHint,
      VpnPhase.connecting => s.vpn.connectingHint,
      VpnPhase.offline => s.vpn.offlineHint,
      VpnPhase.reconnecting || VpnPhase.failed => s.vpn.trafficHeld,
      VpnPhase.connected => [
        if (since != null) formatDuration(DateTime.now().difference(since)),
        if (status.address.isNotEmpty)
          'IP ${maskAddress(status.address, reveal: StoreScope.of(context).revealAddresses)}',
      ].join(' · '),
    };
    return Text(
      text,
      textAlign: TextAlign.center,
      style: status.phase == VpnPhase.connected
          ? TextStyles.mono.copyWith(fontSize: 14)
          : TextStyles.caption.copyWith(fontSize: 13, color: error == null ? null : Palette.dangerText),
    );
  }
}
