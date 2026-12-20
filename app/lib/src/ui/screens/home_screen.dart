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
import 'onboarding_view.dart';
import 'security_screen.dart';
import 'server_screen.dart';

/// Entry screen: onboarding when empty, otherwise the list of servers.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, this.resumeInstall = true});

  /// Whether an install that was running when the app was closed opens again on launch.
  final bool resumeInstall;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    if (!store.isLoaded) {
      return const Scaffold(body: Center(child: KitsuneLogo(size: 72)));
    }
    if (store.servers.isEmpty) return const OnboardingView();
    return _ServerList(resumeInstall: resumeInstall);
  }
}

class _ServerList extends StatefulWidget {
  const _ServerList({required this.resumeInstall});

  final bool resumeInstall;

  @override
  State<_ServerList> createState() => _ServerListState();
}

class _ServerListState extends State<_ServerList> {
  /// Set once the app has reopened an unfinished install, so it happens only after a launch.
  static bool _resumedInstall = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _resumeInstall());
  }

  /// Brings back the progress of an install that was running when the app was closed.
  void _resumeInstall() {
    if (!widget.resumeInstall || _resumedInstall || !mounted) return;
    _resumedInstall = true;
    final installing = StoreScope.read(context).servers.where((x) => x.status == ServerStatus.installing);
    if (installing.length == 1) openScreen(context, InstallScreen(serverId: installing.first.id, attach: true));
  }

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
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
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
                          onPressed: () => _continueSetup(context),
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

  void _continueSetup(BuildContext context) => openScreen(
    context,
    server.status == ServerStatus.installing
        ? InstallScreen(serverId: server.id, attach: true)
        : InstallOptionsScreen(serverId: server.id),
  );

  Future<void> _copy(BuildContext context, ClientProfile profile) async {
    await copySensitive(configText(profile, ConfigFormat.smart));
    if (context.mounted) showMessage(context, AppStrings.of(context).copied);
  }
}
