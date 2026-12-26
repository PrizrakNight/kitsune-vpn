import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_strings.dart';
import '../../../services/vpn_platform.dart';
import '../../../state/vpn_store.dart';
import '../../../theme/kitsune_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/diagnostics.dart';
import '../../widgets/vpn_widgets.dart';
import 'advanced_settings_screen.dart';
import 'logs_screen.dart';
import 'routing_screen.dart';
import 'usage_screen.dart';

/// Settings tab.
class ClientSettingsScreen extends StatefulWidget {
  const ClientSettingsScreen({super.key});

  @override
  State<ClientSettingsScreen> createState() => _ClientSettingsScreenState();
}

class _ClientSettingsScreenState extends State<ClientSettingsScreen> {
  String _coreVersion = '';

  @override
  void initState() {
    super.initState();
    unawaited(_loadVersion());
  }

  Future<void> _loadVersion() async {
    try {
      final version = await VpnScope.read(context).platform.coreVersion();
      if (mounted) setState(() => _coreVersion = version);
    } on VpnException {
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final store = VpnScope.of(context);
    final settings = store.settings;
    Widget toggle(String key, String title, String text, bool value) =>
        SwitchRow(title: title, subtitle: text, value: value, onChanged: (on) => store.change({key: on}));

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        children: [
          Text(s.vpn.settings, style: TextStyles.headline),
          SectionLabel(s.vpn.protection),
          const SizedBox(height: 8),
          RowGroup(
            children: [
              toggle('killSwitch', 'Kill switch', s.vpn.killSwitchText, settings.killSwitch),
              SwitchRow(
                title: s.vpn.blockIpv6,
                subtitle: s.vpn.blockIpv6Text,
                value: !settings.ipv6,
                onChanged: (on) => store.change({'ipv6': !on}),
              ),
              toggle('blockAds', s.vpn.blockAds, s.vpn.blockAdsText, settings.blockAds),
              ValueRow(
                title: s.vpn.alwaysOn,
                subtitle: s.vpn.alwaysOnText,
                value: '',
                onTap: () => unawaited(_guard(store.platform.openVpnSettings)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SectionLabel(s.vpn.automation),
          const SizedBox(height: 8),
          RowGroup(
            children: [
              toggle('swap', 'Swap', s.vpn.swapSettingText, settings.swap),
              toggle('startOnBoot', s.vpn.startOnBoot, s.vpn.startOnBootText, settings.startOnBoot),
              ValueRow(
                title: s.vpn.battery,
                subtitle: s.vpn.batteryText,
                value: '',
                onTap: () => unawaited(_guard(store.platform.openBatterySettings)),
              ),
              toggle('showSpeed', s.vpn.showSpeed, s.vpn.showSpeedText, settings.showSpeed),
            ],
          ),
          const SizedBox(height: 10),
          SectionLabel(s.vpn.more),
          const SizedBox(height: 8),
          RowGroup(
            children: [
              ValueRow(title: s.vpn.routing, value: '', onTap: () => openScreen(context, const RoutingScreen())),
              ValueRow(title: s.vpn.usage, value: '', onTap: () => openScreen(context, const UsageScreen())),
              ValueRow(
                title: s.vpn.advanced,
                value: '',
                onTap: () => openScreen(context, const AdvancedSettingsScreen()),
              ),
              ValueRow(title: s.vpn.logs, value: '', onTap: () => openScreen(context, const LogsScreen())),
            ],
          ),
          const SizedBox(height: 10),
          SectionLabel(s.vpn.backup),
          const SizedBox(height: 8),
          RowGroup(
            children: [
              ValueRow(
                title: s.vpn.saveBackup,
                subtitle: s.vpn.saveBackupText,
                value: '',
                onTap: () => unawaited(_saveBackup(store)),
              ),
              ValueRow(title: s.vpn.restoreBackup, value: '', onTap: () => unawaited(_restoreBackup(store))),
            ],
          ),
          const SizedBox(height: 16),
          if (_coreVersion.isNotEmpty)
            Text('Xray $_coreVersion', textAlign: TextAlign.center, style: TextStyles.caption),
        ],
      ),
    );
  }

  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
    } on Exception catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _saveBackup(VpnStore store) => _guard(() async {
    final s = AppStrings.of(context);
    final saved = await store.platform.saveFile('kitsune-vpn.json', store.exportBackup());
    if (saved && mounted) showMessage(context, s.vpn.saved);
  });

  Future<void> _restoreBackup(VpnStore store) => _guard(() async {
    final s = AppStrings.of(context);
    final text = await store.platform.readFile();
    if (text == null || !mounted) return;
    if (!await confirm(context, title: s.vpn.restoreQuestion, action: s.vpn.replace)) return;
    store.importBackup(text);
    if (mounted) showMessage(context, s.done);
  });
}
