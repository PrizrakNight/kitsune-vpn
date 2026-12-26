import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_strings.dart';
import '../../../models/vpn_settings.dart';
import '../../../services/vpn_platform.dart';
import '../../../state/vpn_store.dart';
import '../../../theme/kitsune_theme.dart';
import '../../../theme/palette.dart';
import '../../widgets/common.dart';
import '../../widgets/diagnostics.dart';

/// Rules by domain, address or port. The first matching one wins, so their order matters.
class RulesScreen extends StatelessWidget {
  const RulesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final store = VpnScope.of(context);
    final rules = store.settings.rules;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
              child: ScreenHeader(
                title: s.vpn.rules,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: s.vpn.paste,
                      onPressed: () => unawaited(_paste(context, store)),
                      icon: const Icon(Icons.content_paste, color: Palette.textSecondary),
                    ),
                    IconButton(
                      tooltip: s.copy,
                      onPressed: rules.isEmpty ? null : () => unawaited(_copy(context, rules)),
                      icon: const Icon(Icons.copy_rounded, color: Palette.textSecondary),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: rules.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text(s.vpn.noRules, textAlign: TextAlign.center, style: TextStyles.body),
                      ),
                    )
                  : ReorderableListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      itemCount: rules.length,
                      onReorderItem: (from, to) => _save(
                        store,
                        [...rules]
                          ..removeAt(from)
                          ..insert(to, rules[from]),
                      ),
                      itemBuilder: (context, index) => Padding(
                        key: ValueKey('$index-${rules[index].name}'),
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _RuleCard(
                          rule: rules[index],
                          onTap: () => openScreen(context, RuleEditScreen(index: index)),
                          onToggle: (on) => _save(store, [
                            for (final (i, rule) in rules.indexed) i == index ? rule.withEnabled(on) : rule,
                          ]),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: BottomActions(
        children: [
          FilledButton.icon(
            onPressed: () => openScreen(context, const RuleEditScreen()),
            icon: const Icon(Icons.add),
            label: Text(s.vpn.addRule),
          ),
        ],
      ),
    );
  }

  void _save(VpnStore store, List<RoutingRule> rules) => store.change({
    'rules': [for (final rule in rules) rule.toJson()],
  });

  Future<void> _copy(BuildContext context, List<RoutingRule> rules) async {
    final text = const JsonEncoder.withIndent('  ').convert([for (final rule in rules) rule.toJson()]);
    await Clipboard.setData(ClipboardData(text: text));
    if (context.mounted) showMessage(context, AppStrings.of(context).copied);
  }

  Future<void> _paste(BuildContext context, VpnStore store) async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    try {
      final list = jsonDecode(data?.text ?? '') as List<Object?>;
      final rules = list.cast<Map<String, Object?>>().map(RoutingRule.fromJson);
      _save(store, [...store.settings.rules, ...rules]);
    } on Object {
      if (context.mounted) showError(context, const FormatException());
    }
  }
}

class _RuleCard extends StatelessWidget {
  const _RuleCard({required this.rule, required this.onTap, required this.onToggle});

  final RoutingRule rule;
  final VoidCallback onTap;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final matches = [...rule.domains, ...rule.ips, if (rule.port.isNotEmpty) ':${rule.port}', ...rule.protocols];
    return RowGroup(
      children: [
        SettingRow(
          title: rule.name.isEmpty ? matches.take(2).join(', ') : rule.name,
          subtitle: '${targetName(s, rule.target)} · ${matches.take(4).join(', ')}',
          trailing: Switch(value: rule.enabled, onChanged: onToggle),
          onTap: onTap,
        ),
      ],
    );
  }
}

String targetName(AppStrings s, RuleTarget target) => switch (target) {
  RuleTarget.proxy => s.vpn.throughVpn,
  RuleTarget.direct => s.vpn.pastVpn,
  RuleTarget.block => s.vpn.block,
};

/// Creates a rule or edits the one at [index].
class RuleEditScreen extends StatefulWidget {
  const RuleEditScreen({super.key, this.index});

  final int? index;

  @override
  State<RuleEditScreen> createState() => _RuleEditScreenState();
}

class _RuleEditScreenState extends State<RuleEditScreen> {
  late final RoutingRule _initial = widget.index == null
      ? const RoutingRule(name: '')
      : VpnScope.read(context).settings.rules[widget.index!];
  late RuleTarget _target = _initial.target;
  late final TextEditingController _name = TextEditingController(text: _initial.name);
  late final TextEditingController _domains = TextEditingController(text: _initial.domains.join('\n'));
  late final TextEditingController _ips = TextEditingController(text: _initial.ips.join('\n'));
  late final TextEditingController _port = TextEditingController(text: _initial.port);
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _domains.dispose();
    _ips.dispose();
    _port.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          children: [
            ScreenHeader(
              title: widget.index == null ? s.vpn.addRule : s.vpn.edit,
              trailing: widget.index == null
                  ? null
                  : FramedIconButton(icon: Icons.delete_outline, tooltip: s.delete, onPressed: _delete),
            ),
            const SizedBox(height: 16),
            SegmentedPicker<RuleTarget>(
              values: RuleTarget.values,
              selected: _target,
              labelOf: (target) => targetName(s, target),
              onChanged: (target) => setState(() => _target = target),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _name,
              decoration: InputDecoration(labelText: s.vpn.name),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _domains,
              minLines: 3,
              maxLines: 8,
              autocorrect: false,
              style: TextStyles.mono,
              decoration: InputDecoration(labelText: s.vpn.domains, hintText: 'domain:example.com\ngeosite:google'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _ips,
              minLines: 2,
              maxLines: 8,
              autocorrect: false,
              style: TextStyles.mono,
              decoration: InputDecoration(labelText: s.vpn.ips, hintText: '10.0.0.0/8\ngeoip:ru'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _port,
              style: TextStyles.mono,
              decoration: InputDecoration(labelText: s.vpn.port, hintText: '80,443,1000-2000'),
            ),
            const SizedBox(height: 10),
            Text(s.vpn.ruleHint, style: TextStyles.caption),
            const SizedBox(height: 16),
            FilledButton(onPressed: _busy ? null : _save, child: Text(s.save)),
          ],
        ),
      ),
    );
  }

  static List<String> _lines(TextEditingController controller) =>
      controller.text.split(RegExp(r'[\n,]')).map((line) => line.trim()).where((line) => line.isNotEmpty).toList();

  Future<void> _save() async {
    final store = VpnScope.read(context);
    final rule = RoutingRule(
      name: _name.text.trim(),
      enabled: _initial.enabled,
      target: _target,
      domains: _lines(_domains),
      ips: _lines(_ips),
      port: _port.text.trim(),
      network: _initial.network,
      protocols: _initial.protocols,
    );
    if (rule.domains.isEmpty && rule.ips.isEmpty && rule.port.isEmpty && rule.protocols.isEmpty) {
      showError(context, const FormatException());
      return;
    }
    final rules = [...store.settings.rules];
    widget.index == null ? rules.add(rule) : rules[widget.index!] = rule;
    setState(() => _busy = true);
    try {
      await _check(store, rule);
      store.change({
        'rules': [for (final rule in rules) rule.toJson()],
      });
      if (mounted) Navigator.of(context).pop();
    } on VpnException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showError(context, e);
    }
  }

  /// Lets the core reject a mistyped rule now rather than at the next connection.
  Future<void> _check(VpnStore store, RoutingRule rule) => store.platform.check({
    'nodes': [
      {
        'id': 'check',
        'profile': {'protocol': 'socks', 'address': '127.0.0.1', 'port': 1},
      },
    ],
    'settings': {
      'mode': 'all',
      'rules': [rule.withEnabled(true).toJson()],
    },
  });

  void _delete() {
    final store = VpnScope.read(context);
    final rules = [...store.settings.rules]..removeAt(widget.index!);
    Navigator.of(context).pop();
    store.change({
      'rules': [for (final rule in rules) rule.toJson()],
    });
  }
}
