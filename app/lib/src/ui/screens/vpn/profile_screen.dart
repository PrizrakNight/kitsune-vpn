import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_strings.dart';
import '../../../models/vpn_profile.dart';
import '../../../state/vpn_store.dart';
import '../../../theme/kitsune_theme.dart';
import '../../../theme/palette.dart';
import '../../../util/platform_bridge.dart';
import '../../widgets/common.dart';
import '../../widgets/diagnostics.dart';
import '../../widgets/visuals.dart';
import '../../widgets/vpn_widgets.dart';
import 'profile_edit_screen.dart';

/// One profile: latency, sharing, the chain, editing and removal.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, required this.profileId});

  final String profileId;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final store = VpnScope.of(context);
    final profile = store.byId(profileId);
    if (profile == null) return const Scaffold();
    final isOwn = profile.serverId != null;

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          children: [
            ScreenHeader(title: profile.name, subtitle: profile.summary),
            const SizedBox(height: 16),
            RowGroup(
              children: [
                if (!profile.isCustom)
                  SettingRow(
                    title: s.vpn.address,
                    trailing: Flexible(
                      child: Text(
                        '${profile.address}:${profile.port}',
                        textAlign: TextAlign.right,
                        style: TextStyles.mono,
                      ),
                    ),
                  ),
                if (profile.text('serverName').isNotEmpty)
                  SettingRow(
                    title: s.vpn.looksLike,
                    trailing: Flexible(
                      child: Text(profile.text('serverName'), textAlign: TextAlign.right, style: TextStyles.mono),
                    ),
                  ),
                SettingRow(
                  title: s.vpn.latency,
                  subtitle: s.vpn.latencyHint,
                  trailing: profile.latency == null && !store.measuring.contains(profile.id)
                      ? const Icon(Icons.speed, color: Palette.link)
                      : LatencyLabel(latency: profile.latency, isMeasuring: store.measuring.contains(profile.id)),
                  onTap: () => unawaited(_guard(context, () => store.measure(ids: [profile.id]))),
                ),
                if (!profile.isCustom) ...[
                  SwitchRow(
                    title: s.vpn.useInSwap,
                    subtitle: s.vpn.useInSwapHint,
                    value: profile.inSwap,
                    onChanged: (on) => store.setInSwap(profile.id, on),
                  ),
                  ValueRow(
                    title: s.vpn.via,
                    subtitle: s.vpn.viaHint,
                    value: store.byId(profile.viaId)?.name ?? s.vpn.directly,
                    onTap: () => unawaited(_chooseVia(context, store, profile)),
                  ),
                ],
              ],
            ),
            if (profile.needsPin) ...[
              const SizedBox(height: 12),
              InfoBanner(tone: Tone.warning, icon: Icons.warning_amber, text: s.vpn.errorNeedsPin),
            ],
            const SizedBox(height: 16),
            if (!profile.isCustom) ...[
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => unawaited(_copyLink(context, store, profile)),
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      label: Text(s.vpn.link),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => unawaited(_showQr(context, store, profile)),
                      icon: const Icon(Icons.qr_code_2, size: 18),
                      label: Text(s.qrCode),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
            ],
            OutlinedButton.icon(
              onPressed: () => unawaited(_copyConfig(context, store, profile)),
              icon: const Icon(Icons.data_object, size: 18),
              label: Text(s.vpn.copyFullConfig),
            ),
            const SizedBox(height: 10),
            if (isOwn)
              InfoBanner(icon: Icons.dns_outlined, text: s.vpn.ownProfile)
            else ...[
              OutlinedButton.icon(
                onPressed: () => openScreen(context, ProfileEditScreen(profile: profile)),
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: Text(s.vpn.edit),
              ),
              const SizedBox(height: 10),
              TextButton.icon(
                onPressed: () => unawaited(_delete(context, store, profile)),
                icon: const Icon(Icons.delete_outline, color: Palette.danger),
                label: Text(s.delete, style: const TextStyle(color: Palette.danger)),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _guard(BuildContext context, Future<void> Function() action) async {
    try {
      await action();
    } on Exception catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  Future<void> _copyLink(BuildContext context, VpnStore store, VpnProfile profile) => _guard(context, () async {
    await copySensitive(await store.platform.link(profile.fields));
    if (context.mounted) showMessage(context, AppStrings.of(context).copied);
  });

  Future<void> _copyConfig(BuildContext context, VpnStore store, VpnProfile profile) => _guard(context, () async {
    final session = {
      'nodes': [store.node(profile)],
      'settings': store.settings.change({'proxyOnly': true}).toCore(),
    };
    final config = await store.platform.config(session);
    await copySensitive(const JsonEncoder.withIndent('  ').convert(jsonDecode(config)));
    if (context.mounted) showMessage(context, AppStrings.of(context).copied);
  });

  Future<void> _showQr(BuildContext context, VpnStore store, VpnProfile profile) => _guard(context, () async {
    final link = await store.platform.link(profile.fields);
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(profile.name, style: TextStyles.cardTitle),
        content: QrView(data: link),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(AppStrings.of(context).close))],
      ),
    );
  });

  Future<void> _delete(BuildContext context, VpnStore store, VpnProfile profile) async {
    final s = AppStrings.of(context);
    if (!await confirm(context, title: s.vpn.deleteQuestion(profile.name), action: s.delete)) return;
    if (context.mounted) Navigator.of(context).pop();
    store.remove([profile.id]);
  }

  Future<void> _chooseVia(BuildContext context, VpnStore store, VpnProfile profile) async {
    final s = AppStrings.of(context);
    final choices = [
      for (final other in store.profiles)
        if (other.id != profile.id && !other.isCustom && !other.needsPin) other,
    ];
    final chosen = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.7),
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(title: Text(s.vpn.directly), onTap: () => Navigator.pop(context, '')),
            for (final other in choices)
              ListTile(
                title: Text(other.name),
                subtitle: Text(other.summary),
                selected: other.id == profile.viaId,
                onTap: () => Navigator.pop(context, other.id),
              ),
          ],
        ),
      ),
    );
    if (chosen != null) store.setVia(profile.id, chosen.isEmpty ? null : chosen);
  }
}
