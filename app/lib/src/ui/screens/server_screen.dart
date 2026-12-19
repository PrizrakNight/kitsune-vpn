import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_strings.dart';
import '../../l10n/server_text.dart';
import '../../models/server.dart';
import '../../models/server_message.dart';
import '../../state/server_store.dart';
import '../../theme/kitsune_theme.dart';
import '../../theme/palette.dart';
import '../config_text.dart';
import '../widgets/common.dart';
import '../widgets/visuals.dart';
import 'install_options_screen.dart';
import 'security_screen.dart';

enum _MenuAction { reinstall, delete }

/// A ready server: client configs, QR code and maintenance actions.
class ServerScreen extends StatefulWidget {
  const ServerScreen({super.key, required this.serverId});

  final String serverId;

  @override
  State<ServerScreen> createState() => _ServerScreenState();
}

class _ServerScreenState extends State<ServerScreen> {
  int _profileIndex = 0;
  ConfigFormat _format = ConfigFormat.smart;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final store = StoreScope.of(context);
    final server = store.byId(widget.serverId);
    if (server == null) return const Scaffold();

    final summary = server.summary;
    final profiles = summary?.clients ?? const <ClientProfile>[];
    final profile = profiles.isEmpty ? null : profiles[_profileIndex.clamp(0, profiles.length - 1)];

    return Scaffold(
      body: SafeArea(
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
              _StatusCard(server: server, summary: summary),
              const SizedBox(height: 18),
              if (profile != null) ...[
                SectionLabel(s.configForDevice),
                const SizedBox(height: 8),
                SegmentedPicker<int>(
                  values: List.generate(profiles.length, (i) => i),
                  selected: profiles.indexOf(profile),
                  labelOf: (i) => profiles[i].name,
                  onChanged: (i) => setState(() => _profileIndex = i),
                ),
                const SizedBox(height: 16),
                SectionLabel(s.configFormat),
                const SizedBox(height: 8),
                SegmentedPicker<ConfigFormat>(
                  values: ConfigFormat.values,
                  selected: _format,
                  labelOf: (f) => switch (f) {
                    ConfigFormat.smart => s.formatSmart,
                    ConfigFormat.full => s.formatFull,
                    ConfigFormat.link => s.formatLink,
                  },
                  onChanged: (f) => setState(() => _format = f),
                ),
                const SizedBox(height: 10),
                Text(switch (_format) {
                  ConfigFormat.smart => s.formatSmartHint,
                  ConfigFormat.full => s.formatFullHint,
                  ConfigFormat.link => s.formatLinkHint,
                }, style: TextStyles.caption),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () => _copy(configText(profile, _format), s.copied),
                  icon: const Icon(Icons.copy_rounded),
                  label: Text(s.copyFor(profile.name)),
                ),
                const SizedBox(height: 10),
                Text(
                  _format == ConfigFormat.link ? s.pasteHintLink : s.pasteHintJson,
                  textAlign: TextAlign.center,
                  style: TextStyles.caption,
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _showQr(profile),
                        icon: const Icon(Icons.qr_code_2),
                        label: Text(s.qrCode),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: profile.hysteriaLink.isEmpty
                            ? () => showMessage(context, s.noBackup)
                            : () => _copy(profile.hysteriaLink, s.backupCopied),
                        icon: const Icon(Icons.bolt_outlined),
                        label: Text(s.backupLink),
                      ),
                    ),
                  ],
                ),
              ],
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
    );
  }

  Widget _menu(AppStrings s, Server server) => PopupMenuButton<_MenuAction>(
    icon: const Icon(Icons.more_vert, color: Palette.textSecondary),
    color: Palette.surfaceMuted,
    onSelected: (action) => switch (action) {
      _MenuAction.reinstall => openScreen(context, InstallOptionsScreen(serverId: server.id)),
      _MenuAction.delete => _confirmDelete(s, server),
    },
    itemBuilder: (_) => [
      PopupMenuItem(value: _MenuAction.reinstall, child: Text(s.reinstall)),
      PopupMenuItem(
        value: _MenuAction.delete,
        child: Text(s.deleteServer, style: const TextStyle(color: Palette.danger)),
      ),
    ],
  );

  Future<void> _copy(String text, String message) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) showMessage(context, message);
  }

  void _showQr(ClientProfile profile) {
    unawaited(
      showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(profile.name, style: TextStyles.title),
          content: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
            child: QrView(data: profile.vlessLink),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(AppStrings.of(context).close))],
        ),
      ),
    );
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
  const _StatusCard({required this.server, required this.summary});

  final Server server;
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
