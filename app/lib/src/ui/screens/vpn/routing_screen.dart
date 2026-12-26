import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_strings.dart';
import '../../../models/vpn_settings.dart';
import '../../../services/vpn_platform.dart';
import '../../../state/vpn_store.dart';
import '../../../theme/kitsune_theme.dart';
import '../../../theme/palette.dart';
import '../../widgets/common.dart';
import '../../widgets/vpn_widgets.dart';
import 'rules_screen.dart';

/// Chooses what goes through the VPN: the mode, the apps and the rules.
class RoutingScreen extends StatefulWidget {
  const RoutingScreen({super.key});

  @override
  State<RoutingScreen> createState() => _RoutingScreenState();
}

class _RoutingScreenState extends State<RoutingScreen> {
  List<InstalledApp>? _apps;
  String _query = '';
  bool _showSystem = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadApps());
  }

  Future<void> _loadApps() async {
    final store = VpnScope.read(context);
    var apps = const <InstalledApp>[];
    try {
      apps = await store.platform.apps();
    } on VpnException {
      // The list stays empty; the modes and the rules still work.
    }
    final chosen = {...store.settings.bypassApps, ...store.settings.selectedApps};
    apps.sort((a, b) {
      final byChoice = (chosen.contains(a.package) ? 0 : 1).compareTo(chosen.contains(b.package) ? 0 : 1);
      return byChoice != 0 ? byChoice : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    if (mounted) setState(() => _apps = apps);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final store = VpnScope.of(context);
    final settings = store.settings;
    final onlySelected = settings.mode == RoutingMode.apps;
    final chosen = onlySelected ? settings.selectedApps : settings.bypassApps;
    final query = _query.toLowerCase();
    final apps = [
      for (final app in _apps ?? const <InstalledApp>[])
        if ((_showSystem || !app.system || chosen.contains(app.package)) &&
            (app.name.toLowerCase().contains(query) || app.package.contains(query)))
          app,
    ];

    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              sliver: SliverList.list(
                children: [
                  ScreenHeader(title: s.vpn.routing),
                  SectionLabel(s.vpn.whatGoesThrough),
                  const SizedBox(height: 8),
                  for (final mode in RoutingMode.values) ...[
                    ChoiceCard(
                      title: switch (mode) {
                        RoutingMode.smart => s.vpn.modeSmartRecommended,
                        RoutingMode.all => s.vpn.modeAll,
                        RoutingMode.apps => s.vpn.modeApps,
                      },
                      text: switch (mode) {
                        RoutingMode.smart => s.vpn.modeSmartText,
                        RoutingMode.all => s.vpn.modeAllText,
                        RoutingMode.apps => s.vpn.modeAppsText,
                      },
                      selected: settings.mode == mode,
                      onTap: () => store.change({'mode': mode.name}),
                    ),
                    const SizedBox(height: 8),
                  ],
                  RowGroup(
                    children: [
                      ValueRow(
                        title: s.vpn.rules,
                        subtitle: s.vpn.rulesHint,
                        value: '${settings.rules.where((r) => r.enabled).length}',
                        onTap: () => openScreen(context, const RulesScreen()),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(child: SectionLabel(onlySelected ? s.vpn.appsThroughVpn : s.vpn.appsPastVpn)),
                      Text('${chosen.length}', style: TextStyles.mono),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    onChanged: (text) => setState(() => _query = text),
                    decoration: InputDecoration(hintText: s.vpn.searchApps, prefixIcon: const Icon(Icons.search)),
                  ),
                  SwitchRow(
                    title: s.vpn.systemApps,
                    value: _showSystem,
                    onChanged: (on) => setState(() => _showSystem = on),
                  ),
                  if (_apps == null)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                ],
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              sliver: SliverList.builder(
                itemCount: apps.length,
                itemBuilder: (context, index) {
                  final app = apps[index];
                  final isChosen = chosen.contains(app.package);
                  final throughVpn = onlySelected ? isChosen : !isChosen;
                  return _AppRow(
                    key: ValueKey(app.package),
                    app: app,
                    note: throughVpn ? s.vpn.throughVpn : s.vpn.pastVpn,
                    noteColor: throughVpn ? Palette.successText : Palette.warningText,
                    value: isChosen,
                    onChanged: (on) => store.change({
                      onlySelected ? 'selectedApps' : 'bypassApps': [
                        ...chosen.where((p) => p != app.package),
                        if (on) app.package,
                      ],
                    }),
                  );
                },
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              sliver: SliverToBoxAdapter(child: Text(s.vpn.appsHint, style: TextStyles.caption)),
            ),
          ],
        ),
      ),
    );
  }
}

class _AppRow extends StatefulWidget {
  const _AppRow({
    super.key,
    required this.app,
    required this.note,
    required this.noteColor,
    required this.value,
    required this.onChanged,
  });

  final InstalledApp app;
  final String note;
  final Color noteColor;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  State<_AppRow> createState() => _AppRowState();
}

class _AppRowState extends State<_AppRow> {
  late final Future<Uint8List?> _icon = VpnScope.read(context).platform.appIcon(widget.app.package);

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: InkWell(
      onTap: () => widget.onChanged(!widget.value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            FutureBuilder(
              future: _icon,
              builder: (context, snapshot) => SizedBox.square(
                dimension: 36,
                child: snapshot.data == null
                    ? const Icon(Icons.android, color: Palette.textFaint)
                    : Image.memory(snapshot.data!, gaplessPlayback: true),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.app.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15, color: Palette.text),
                  ),
                  Text(widget.note, style: TextStyles.caption.copyWith(color: widget.noteColor)),
                ],
              ),
            ),
            Switch(value: widget.value, onChanged: widget.onChanged),
          ],
        ),
      ),
    ),
  );
}
