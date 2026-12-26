import 'package:material_ui/material_ui.dart';

import '../../l10n/app_strings.dart';
import '../../models/server.dart';
import '../../state/server_store.dart';
import '../../theme/kitsune_theme.dart';
import '../../theme/palette.dart';
import '../../util/platform_bridge.dart';
import '../config_text.dart';
import '../widgets/common.dart';
import '../widgets/visuals.dart';
import 'add_server_screen.dart';
import 'install_options_screen.dart';
import 'install_screen.dart';
import 'security_screen.dart';
import 'server_screen.dart';

/// Own servers with their status and quick actions.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, this.header});

  /// Shown above the list.
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final store = StoreScope.of(context);
    final servers = store.servers;
    final ready = servers.where((x) => x.status == ServerStatus.ready).length;

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 104),
          children: [
            ?header,
            Row(
              children: [
                const KitsuneLogo(size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.appName, style: TextStyles.title.copyWith(fontSize: 20)),
                      Text(s.tagline, style: TextStyles.caption),
                    ],
                  ),
                ),
                FramedIconButton(
                  icon: store.revealAddresses ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                  tooltip: store.revealAddresses ? s.hideAddresses : s.showAddresses,
                  onPressed: store.toggleAddresses,
                ),
              ],
            ),
            const SizedBox(height: 20),
            if (servers.isEmpty)
              const _NoServers()
            else ...[
              KCard(
                color: Palette.surfaceRaised,
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.privacy.toUpperCase(), style: TextStyles.sectionLabel),
                    const SizedBox(height: 4),
                    Text(s.serverCount(servers.length), style: TextStyles.headline),
                    Text(
                      s.serverSummary(ready, servers.length - ready),
                      style: TextStyles.caption.copyWith(fontSize: 13),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [TagChip(s.chipNoLogs), TagChip(s.chipDoh), TagChip(s.chipKeysLocal)],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SectionLabel(s.servers),
              for (final server in servers) ...[
                const SizedBox(height: 10),
                _ServerCard(server: server, reveal: store.revealAddresses),
              ],
            ],
          ],
        ),
      ),
      floatingActionButton: servers.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () => openScreen(context, const AddServerScreen()),
              backgroundColor: Palette.accent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              icon: const Icon(Icons.add),
              label: Text(s.addServer, style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
    );
  }
}

/// Opens the installation of [server] where it was left.
void continueSetup(BuildContext context, Server server) => openScreen(
  context,
  server.status == ServerStatus.installing
      ? InstallScreen(serverId: server.id, attach: true)
      : InstallOptionsScreen(serverId: server.id),
);

/// Explains what an own server is good for.
class _NoServers extends StatelessWidget {
  const _NoServers();

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return KCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(Icons.dns_outlined, size: 40, color: Palette.link),
          const SizedBox(height: 14),
          Text(s.vpn.noServersTitle, textAlign: TextAlign.center, style: TextStyles.title),
          const SizedBox(height: 8),
          Text(s.vpn.noServersText, textAlign: TextAlign.center, style: TextStyles.body),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: () => openScreen(context, const AddServerScreen()),
            icon: const Icon(Icons.add),
            label: Text(s.addServer),
          ),
        ],
      ),
    );
  }
}

class _ServerCard extends StatelessWidget {
  const _ServerCard({required this.server, required this.reveal});

  static final ButtonStyle _compactButton = FilledButton.styleFrom(
    minimumSize: const Size(0, 44),
    padding: const EdgeInsets.symmetric(horizontal: 16),
  );

  final Server server;
  final bool reveal;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final summary = server.summary;
    final (statusLabel, tone) = switch (server.status) {
      ServerStatus.ready => (s.statusReady, Tone.success),
      ServerStatus.installing => (s.statusInstalling, Tone.warning),
      ServerStatus.failed => (s.statusFailed, Tone.danger),
      ServerStatus.added => (s.statusNotInstalled, Tone.neutral),
    };
    final address = summary?.serverIp.isNotEmpty == true ? summary!.serverIp : server.host;
    final score = server.securityScore;

    return KCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(server.displayName, style: TextStyles.cardTitle, overflow: TextOverflow.ellipsis),
              ),
              StatusPill(label: statusLabel, tone: tone),
            ],
          ),
          const SizedBox(height: 8),
          Text(maskAddress(address, reveal: reveal), style: TextStyles.mono),
          if (summary != null || score != null) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (summary != null) const TagChip('XHTTP-Reality', highlighted: true),
                if (summary?.hysteria == true) const TagChip('Hysteria2'),
                if (score != null)
                  ActionChip(
                    onPressed: () => openScreen(context, SecurityScreen(serverId: server.id)),
                    avatar: Icon(Icons.shield_outlined, size: 14, color: toneForScore(score).foreground),
                    label: Text(s.securityScore(score)),
                    labelStyle: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: toneForScore(score).foreground,
                    ),
                    backgroundColor: toneForScore(score).background,
                    side: BorderSide.none,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              TextButton(onPressed: () => _open(context), child: Text(s.open)),
              const SizedBox(width: 8),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: server.status == ServerStatus.ready && summary != null && summary.activeClients.isNotEmpty
                      ? FilledButton.icon(
                          style: _compactButton,
                          onPressed: () => _copy(context, summary.activeClients.first),
                          icon: const Icon(Icons.copy_rounded, size: 16),
                          label: Text(s.copyConfig, overflow: TextOverflow.ellipsis),
                        )
                      : FilledButton(
                          style: _compactButton,
                          onPressed: () => continueSetup(context, server),
                          child: Text(s.continueSetup, overflow: TextOverflow.ellipsis),
                        ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _open(BuildContext context) => openScreen(context, ServerScreen(serverId: server.id));

  Future<void> _copy(BuildContext context, ClientProfile profile) async {
    await copySensitive(configText(profile, ConfigFormat.smart));
    if (context.mounted) showMessage(context, AppStrings.of(context).copied);
  }
}
