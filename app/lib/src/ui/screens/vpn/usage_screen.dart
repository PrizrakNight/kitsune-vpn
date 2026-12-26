import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_strings.dart';
import '../../../services/vpn_platform.dart';
import '../../../state/vpn_store.dart';
import '../../../theme/kitsune_theme.dart';
import '../../../theme/palette.dart';
import '../../vpn_format.dart';
import '../../widgets/common.dart';
import '../../widgets/vpn_widgets.dart';

typedef _Traffic = ({int down, int up});

/// Traffic per day and per server.
class UsageScreen extends StatefulWidget {
  const UsageScreen({super.key});

  @override
  State<UsageScreen> createState() => _UsageScreenState();
}

class _UsageScreenState extends State<UsageScreen> {
  static const int _daysShown = 30;

  Map<String, _Traffic> _days = const {};
  Map<String, _Traffic> _servers = const {};

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final Map<String, Object?> usage;
    try {
      usage = await VpnScope.read(context).platform.usage();
    } on VpnException {
      return;
    }
    final days = <String, _Traffic>{};
    final servers = <String, _Traffic>{};
    _Traffic sum(_Traffic? a, List<Object?> b) =>
        (down: (a?.down ?? 0) + (b[0]! as num).toInt(), up: (a?.up ?? 0) + (b[1]! as num).toInt());
    for (final day in (usage.keys.toList()..sort()).reversed.take(_daysShown)) {
      for (final MapEntry(key: id, :value) in (usage[day]! as Map<String, Object?>).entries) {
        final counters = value! as List<Object?>;
        days[day] = sum(days[day], counters);
        servers[id] = sum(servers[id], counters);
      }
    }
    if (!mounted) return;
    setState(() {
      _days = days;
      _servers = servers;
    });
  }

  Future<void> _clear() async {
    final s = AppStrings.of(context);
    final platform = VpnScope.read(context).platform;
    if (!await confirm(context, title: s.vpn.clearUsage, action: s.vpn.clear)) return;
    await platform.clearUsage();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final store = VpnScope.read(context);
    final total = _days.values.fold<_Traffic>((down: 0, up: 0), (a, b) => (down: a.down + b.down, up: a.up + b.up));
    final peak = _days.values.fold(1, (top, x) => x.down + x.up > top ? x.down + x.up : top);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          children: [
            ScreenHeader(
              title: s.vpn.usage,
              subtitle: s.vpn.usagePeriod(_daysShown),
              trailing: _days.isEmpty
                  ? null
                  : FramedIconButton(
                      icon: Icons.delete_outline,
                      tooltip: s.vpn.clear,
                      onPressed: () => unawaited(_clear()),
                    ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: MetricTile(label: s.vpn.downloaded, value: formatBytes(s, total.down)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: MetricTile(label: s.vpn.uploaded, value: formatBytes(s, total.up)),
                ),
              ],
            ),
            if (_servers.isNotEmpty) ...[
              SectionLabel(s.vpn.byServer),
              const SizedBox(height: 8),
              RowGroup(
                children: [
                  for (final MapEntry(key: id, value: x) in _servers.entries)
                    SettingRow(
                      title: store.byId(id)?.name ?? s.vpn.removedServer,
                      trailing: Text(formatBytes(s, x.down + x.up), style: TextStyles.mono),
                    ),
                ],
              ),
              SectionLabel(s.vpn.byDay),
              const SizedBox(height: 8),
              for (final MapEntry(key: day, value: x) in _days.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      SizedBox(width: 54, child: Text(day.substring(5), style: TextStyles.mono)),
                      Expanded(
                        child: LinearProgressIndicator(
                          value: (x.down + x.up) / peak,
                          minHeight: 8,
                          borderRadius: BorderRadius.circular(4),
                          color: Palette.accent,
                          backgroundColor: Palette.track,
                        ),
                      ),
                      SizedBox(
                        width: 84,
                        child: Text(formatBytes(s, x.down + x.up), textAlign: TextAlign.right, style: TextStyles.mono),
                      ),
                    ],
                  ),
                ),
            ] else ...[
              const SizedBox(height: 40),
              Text(s.vpn.noUsage, textAlign: TextAlign.center, style: TextStyles.body),
            ],
          ],
        ),
      ),
    );
  }
}
