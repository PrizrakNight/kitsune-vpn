import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../l10n/app_strings.dart';
import '../../l10n/server_text.dart';
import '../../models/server.dart';
import '../../models/server_message.dart';
import '../../services/client_manager.dart';
import '../../services/server_access.dart';
import '../../state/server_store.dart';
import '../../state/vpn_store.dart';
import '../../theme/kitsune_theme.dart';
import '../../theme/palette.dart';
import '../widgets/common.dart';
import '../widgets/diagnostics.dart';
import 'client_sheets.dart';
import 'install_options_screen.dart';
import 'security_screen.dart';

enum _MenuAction { addDevice, reinstall, delete }

/// A ready server: its configs, access for other devices and maintenance actions.
class ServerScreen extends StatefulWidget {
  const ServerScreen({
    super.key,
    required this.serverId,
    this.clients = const ClientManager(),
    this.access = const ServerAccess(),
  });

  final String serverId;
  final ClientManager clients;
  final ServerAccess access;

  @override
  State<ServerScreen> createState() => _ServerScreenState();
}

class _ServerScreenState extends State<ServerScreen> {
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  /// Reloads the clients from the server, so expired ones show up as such.
  Future<void> _refresh() async {
    final store = StoreScope.read(context);
    final server = store.byId(widget.serverId);
    if (server == null || server.summary == null) return;
    setState(() => _refreshing = true);
    try {
      final summary = await widget.clients.list(server);
      await store.put(server.copyWith(summary: summary));
    } on Object catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final store = StoreScope.of(context);
    final server = store.byId(widget.serverId);
    if (server == null) return const Scaffold();
    final summary = server.summary;
    final vpn = VpnScope.of(context);
    final profile = server.status == ServerStatus.ready ? vpn.ofServer(server.id) : null;
    final isInUse = profile != null && vpn.status.isOn && vpn.status.activeId == profile.id;

    return Scaffold(
      bottomNavigationBar: profile == null
          ? null
          : BottomActions(
              children: [
                FilledButton.icon(
                  onPressed: () => vpn.openConnected(profile.id),
                  icon: Icon(isInUse ? Icons.verified_user_outlined : Icons.power_settings_new),
                  label: Text(isInUse ? s.vpn.openVpn : s.vpn.connectHere),
                ),
              ],
            ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: [
              ScreenHeader(
                title: server.displayName,
                subtitle: maskAddress(server.host, reveal: store.revealAddresses),
                trailing: _menu(s, server),
              ),
              const SizedBox(height: 16),
              if (summary == null)
                InfoBanner(text: s.notInstalledYet, icon: Icons.info_outline, tone: Tone.warning)
              else ...[
                _StatusCard(summary: summary),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(child: SectionLabel(s.clients)),
                    if (_refreshing)
                      const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                    TextButton.icon(
                      onPressed: () => _addClient(server),
                      icon: const Icon(Icons.add, size: 18),
                      label: Text(s.addClient),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                if (summary.clients.isEmpty)
                  Text(s.noClients, style: TextStyles.caption)
                else
                  RowGroup(
                    children: [
                      for (final client in summary.clients)
                        SettingRow(
                          title: client.name,
                          subtitle: validityText(context, client),
                          trailing: Icon(
                            client.active ? Icons.chevron_right : Icons.block,
                            color: client.active ? Palette.textMuted : Palette.danger,
                          ),
                          onTap: () => _openClient(server, client),
                        ),
                    ],
                  ),
              ],
              const SizedBox(height: 18),
              KCard(
                padding: EdgeInsets.zero,
                child: Material(
                  type: MaterialType.transparency,
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
                    leading: Icon(
                      Icons.shield_outlined,
                      color: server.securityScore == null
                          ? Palette.accentSoft
                          : toneForScore(server.securityScore!).foreground,
                    ),
                    title: Text(s.checkSecurity, style: TextStyles.cardTitle),
                    subtitle: server.securityScore == null
                        ? null
                        : Text(s.securityScore(server.securityScore!), style: TextStyles.caption),
                    trailing: const Icon(Icons.chevron_right, color: Palette.textMuted),
                    onTap: () => openScreen(context, SecurityScreen(serverId: server.id)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _menu(AppStrings s, Server server) => PopupMenuButton<_MenuAction>(
    icon: const Icon(Icons.more_vert, color: Palette.textSecondary),
    color: Palette.surfaceMuted,
    onSelected: (action) => switch (action) {
      _MenuAction.addDevice => _addDevice(server),
      _MenuAction.reinstall => openScreen(context, InstallOptionsScreen(serverId: server.id)),
      _MenuAction.delete => _confirmDelete(s, server),
    },
    itemBuilder: (_) => [
      PopupMenuItem(value: _MenuAction.addDevice, child: Text(s.addDevice)),
      PopupMenuItem(value: _MenuAction.reinstall, child: Text(s.reinstall)),
      PopupMenuItem(
        value: _MenuAction.delete,
        child: Text(s.deleteServer, style: const TextStyle(color: Palette.danger)),
      ),
    ],
  );

  Future<void> _addClient(Server server) async {
    final store = StoreScope.read(context);
    final client = await showModalBottomSheet<ClientProfile>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => AddClientSheet(onCreate: (name, expires) => widget.clients.add(server, name, expires: expires)),
    );
    if (client == null || !mounted) return;
    final current = store.byId(server.id) ?? server;
    final summary = current.summary;
    if (summary != null) {
      await store.put(current.copyWith(summary: summary.copyWith(clients: [...summary.clients, client])));
    }
    if (mounted) _openClient(server, client);
  }

  void _openClient(Server server, ClientProfile client) {
    final store = StoreScope.read(context);
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => ClientSheet(
          client: client,
          onRevoke: () async {
            await widget.clients.revoke(server, client.id);
            final current = store.byId(server.id) ?? server;
            final summary = current.summary;
            if (summary != null) {
              await store.put(
                current.copyWith(
                  summary: summary.copyWith(clients: summary.clients.where((c) => c.id != client.id).toList()),
                ),
              );
            }
          },
        ),
      ),
    );
  }

  Future<void> _addDevice(Server server) async {
    final added = await showDialog<bool>(
      context: context,
      builder: (_) => AddDeviceDialog(onAuthorize: (code) => widget.access.authorizeDevice(server, code)),
    );
    if (added == true && mounted) showMessage(context, AppStrings.of(context).deviceAdded);
  }

  Future<void> _confirmDelete(AppStrings s, Server server) async {
    final store = StoreScope.read(context);
    final navigator = Navigator.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.deleteServer, style: TextStyles.title),
        content: Text(s.deleteServerConfirm, style: TextStyles.body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(s.cancel)),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.delete, style: const TextStyle(color: Palette.danger)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    navigator.pop();
    await store.remove(server.id);
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.summary});

  final ServerSummary summary;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return KCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              StatusPill(label: s.statusReady, tone: Tone.success),
              const TagChip('XHTTP-Reality', highlighted: true),
              if (summary.hysteria) const TagChip('Hysteria2'),
              if (summary.adblock) const TagChip('AdBlock'),
            ],
          ),
          if (summary.verify.isNotEmpty) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [for (final check in summary.verify) _VerifyChip(text: s.verify(check), level: check.level)],
            ),
          ],
        ],
      ),
    );
  }
}

class _VerifyChip extends StatelessWidget {
  const _VerifyChip({required this.text, required this.level});

  final String text;
  final MessageLevel level;

  @override
  Widget build(BuildContext context) {
    final tone = switch (level) {
      MessageLevel.info => Tone.success,
      MessageLevel.warn => Tone.warning,
      MessageLevel.error => Tone.danger,
    };
    final icon = switch (level) {
      MessageLevel.info => Icons.check,
      MessageLevel.warn => Icons.priority_high,
      MessageLevel.error => Icons.close,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: tone.background, borderRadius: BorderRadius.circular(10)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: tone.foreground),
          const SizedBox(width: 6),
          Flexible(
            child: Text(text, style: TextStyle(fontSize: 12.5, color: tone.foreground)),
          ),
        ],
      ),
    );
  }
}
