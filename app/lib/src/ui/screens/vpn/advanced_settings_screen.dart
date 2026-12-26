import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_strings.dart';
import '../../../services/geodata_updater.dart';
import '../../../state/vpn_store.dart';
import '../../../theme/kitsune_theme.dart';
import '../../../util/platform_bridge.dart';
import '../../widgets/common.dart';
import '../../widgets/diagnostics.dart';
import '../../widgets/vpn_widgets.dart';

/// Settings that most people never need: DNS, fragmentation, the local proxy and the like.
class AdvancedSettingsScreen extends StatefulWidget {
  const AdvancedSettingsScreen({super.key, this.updater = const GeodataUpdater()});

  final GeodataUpdater updater;

  @override
  State<AdvancedSettingsScreen> createState() => _AdvancedSettingsScreenState();
}

class _AdvancedSettingsScreenState extends State<AdvancedSettingsScreen> {
  bool _updating = false;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final store = VpnScope.of(context);
    final settings = store.settings;
    Widget toggle(String key, String title, String text, bool value) =>
        SwitchRow(title: title, subtitle: text, value: value, onChanged: (on) => store.change({key: on}));
    Widget text(String key, String title, String value, {Object? Function(String text)? parse, int maxLines = 1}) =>
        ValueRow(
          title: title,
          value: value.replaceAll('\n', ', '),
          onTap: () => unawaited(_edit(store, key, title, value, parse ?? (x) => x, maxLines)),
        );

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          children: [
            ScreenHeader(title: s.vpn.advanced),
            const SectionLabel('DNS'),
            const SizedBox(height: 8),
            RowGroup(
              children: [
                text(
                  'remoteDns',
                  s.vpn.remoteDns,
                  settings.remoteDns.join('\n'),
                  parse: (x) => _lines(x).isEmpty ? null : _lines(x),
                  maxLines: 4,
                ),
                text('directDns', s.vpn.directDns, settings.directDns, parse: (x) => x.isEmpty ? null : x),
                text(
                  'hosts',
                  s.vpn.hosts,
                  [for (final MapEntry(:key, :value) in settings.hosts.entries) '$key $value'].join('\n'),
                  parse: (x) => {
                    for (final line in _lines(x))
                      if (line.split(RegExp(r'\s+')) case [final host, final address]) host: address,
                  },
                  maxLines: 6,
                ),
                toggle('fakeDns', 'FakeDNS', s.vpn.fakeDnsText, settings.fakeDns),
              ],
            ),
            SectionLabel(s.vpn.traffic),
            const SizedBox(height: 8),
            RowGroup(
              children: [
                toggle('fragment', s.vpn.fragment, s.vpn.fragmentText, settings.fragment),
                if (settings.fragment) ...[
                  text('fragmentPackets', s.vpn.fragmentPackets, settings.fragmentPackets),
                  text('fragmentLength', s.vpn.fragmentLength, settings.fragmentLength),
                  text('fragmentInterval', s.vpn.fragmentInterval, settings.fragmentInterval),
                ],
                toggle('sniffing', s.vpn.sniffing, s.vpn.sniffingText, settings.sniffing),
                text('mtu', 'MTU', '${settings.mtu}', parse: _number(1280, 9000)),
                text('probeUrl', s.vpn.probeUrl, settings.probeUrl),
              ],
            ),
            SectionLabel(s.vpn.localProxy),
            const SizedBox(height: 8),
            RowGroup(
              children: [
                toggle('localProxy', s.vpn.localProxy, s.vpn.localProxyText, settings.localProxy),
                toggle('proxyOnly', s.vpn.proxyOnly, s.vpn.proxyOnlyText, settings.proxyOnly),
                if (settings.localProxy || settings.proxyOnly) ...[
                  toggle('localLan', s.vpn.shareLan, s.vpn.shareLanText, settings.localLan),
                  text('localPort', s.vpn.port, '${settings.localPort}', parse: _number(1024, 65535)),
                  SettingRow(
                    title: s.vpn.proxyLogin,
                    subtitle: '${settings.localUser} : ${settings.localPassword}',
                    trailing: const Icon(Icons.copy_rounded, size: 18),
                    onTap: () => unawaited(_copyLogin(settings.localUser, settings.localPassword)),
                  ),
                ],
              ],
            ),
            SectionLabel(s.vpn.lists),
            const SizedBox(height: 8),
            RowGroup(
              children: [
                SettingRow(
                  title: s.vpn.updateLists,
                  subtitle: s.vpn.updateListsText,
                  trailing: _updating
                      ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.refresh),
                  onTap: _updating ? null : () => unawaited(_updateLists(store)),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(s.vpn.advancedHint, style: TextStyles.caption),
          ],
        ),
      ),
    );
  }

  static List<String> _lines(String text) =>
      text.split(RegExp(r'[\n,]')).map((line) => line.trim()).where((line) => line.isNotEmpty).toList();

  static int? Function(String) _number(int from, int to) => (text) {
    final number = int.tryParse(text);
    return number == null || number < from || number > to ? null : number;
  };

  /// Changes one setting; [parse] returns `null` for unacceptable text, which leaves the setting as it was.
  Future<void> _edit(
    VpnStore store,
    String key,
    String title,
    String value,
    Object? Function(String text) parse,
    int maxLines,
  ) async {
    final text = await askText(context, title: title, initial: value, maxLines: maxLines);
    if (text == null || !mounted) return;
    final parsed = parse(text);
    if (parsed == null) {
      showError(context, const FormatException());
    } else {
      store.change({key: parsed});
    }
  }

  Future<void> _copyLogin(String user, String password) async {
    await copySensitive('$user:$password');
    if (mounted) showMessage(context, AppStrings.of(context).copied);
  }

  Future<void> _updateLists(VpnStore store) async {
    final s = AppStrings.of(context);
    setState(() => _updating = true);
    try {
      await widget.updater.update(await store.platform.geodataPath());
      if (mounted) showMessage(context, s.vpn.listsUpdated);
    } on Exception catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _updating = false);
    }
  }
}
