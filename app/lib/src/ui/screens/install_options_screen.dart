import 'package:material_ui/material_ui.dart';

import '../../l10n/app_strings.dart';
import '../../models/install_options.dart';
import '../../state/server_store.dart';
import '../../theme/kitsune_theme.dart';
import '../../theme/palette.dart';
import '../widgets/common.dart';
import 'install_screen.dart';

/// Step 2 of adding a server: installation options with recommended defaults.
class InstallOptionsScreen extends StatefulWidget {
  const InstallOptionsScreen({super.key, required this.serverId});

  final String serverId;

  @override
  State<InstallOptionsScreen> createState() => _InstallOptionsScreenState();
}

class _InstallOptionsScreenState extends State<InstallOptionsScreen> {
  InstallOptions? _options;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _options ??= StoreScope.read(context).byId(widget.serverId)?.options ?? const InstallOptions();
  }

  void _update(InstallOptions options) => setState(() => _options = options);

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final o = _options!;
    final server = StoreScope.of(context).byId(widget.serverId);

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          children: [
            ScreenHeader(
              title: s.options,
              subtitle: '${s.stepOptions} · ${server?.displayName ?? ''}',
            ),
            const SizedBox(height: 18),
            const StepBar(colors: [Palette.accent, Palette.accent]),
            const SizedBox(height: 18),
            InfoBanner(text: s.recommendedBanner, icon: Icons.check),
            const SizedBox(height: 12),
            SectionLabel(s.sectionCamouflage),
            const SizedBox(height: 8),
            RowGroup(
              children: [
                ValueRow(
                  title: s.ownDomain,
                  subtitle: s.ownDomainHint,
                  value: o.domain.isEmpty ? s.notSet : o.domain,
                  highlight: o.domain.isNotEmpty,
                  onTap: _editDomain,
                ),
                if (o.domain.isEmpty)
                  ValueRow(
                    title: s.camouflageSite,
                    subtitle: s.camouflageSiteHint,
                    value: o.realitySni == 'auto' ? s.auto : o.realitySni,
                    highlight: true,
                    onTap: _editSni,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            SectionLabel(s.sectionProfiles),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final name in o.clients)
                  InputChip(
                    label: Text(name),
                    avatar: const Icon(Icons.smartphone, size: 16, color: Palette.accentSoft),
                    labelStyle: const TextStyle(color: Palette.text, fontWeight: FontWeight.w500),
                    backgroundColor: Palette.plumSelected,
                    side: BorderSide.none,
                    onDeleted: o.clients.length > 1
                        ? () => _update(o.copyWith(clients: [...o.clients]..remove(name)))
                        : null,
                  ),
                ActionChip(
                  avatar: const Icon(Icons.add, size: 16, color: Palette.textSecondary),
                  label: Text(s.addProfile),
                  backgroundColor: Colors.transparent,
                  side: const BorderSide(color: Palette.border),
                  onPressed: _addProfile,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(s.profilesNote, style: TextStyles.caption),
            const SizedBox(height: 12),
            SectionLabel(s.sectionProtocols),
            const SizedBox(height: 8),
            RowGroup(
              children: [
                SettingRow(
                  title: s.protocolMain,
                  subtitle: s.protocolMainHint,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.lock_outline, size: 14, color: Palette.textMuted),
                      const SizedBox(width: 6),
                      Text(s.always, style: TextStyles.caption),
                    ],
                  ),
                ),
                SwitchRow(
                  title: s.hysteria,
                  subtitle: s.hysteriaHint,
                  value: o.hysteria,
                  onChanged: (v) => _update(o.copyWith(hysteria: v, hysteriaObfs: v && o.hysteriaObfs)),
                ),
                if (o.hysteria)
                  SwitchRow(
                    title: s.obfuscation,
                    subtitle: s.obfuscationHint,
                    value: o.hysteriaObfs,
                    onChanged: (v) => _update(o.copyWith(hysteriaObfs: v)),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            SectionLabel(s.sectionProtection),
            const SizedBox(height: 8),
            RowGroup(
              children: [
                SwitchRow(
                  title: s.firewall,
                  subtitle: s.firewallHint,
                  value: o.firewall,
                  onChanged: (v) => _update(o.copyWith(firewall: v)),
                ),
                SwitchRow(
                  title: s.adblock,
                  subtitle: s.adblockHint,
                  value: o.adblock,
                  onChanged: (v) => _update(o.copyWith(adblock: v)),
                ),
                SwitchRow(
                  title: s.keyOnly,
                  subtitle: s.keyOnlyHint,
                  value: o.disablePassword,
                  onChanged: (v) => _update(o.copyWith(disablePassword: v)),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SectionLabel(s.sectionChecks),
            const SizedBox(height: 8),
            RowGroup(
              children: [
                ValueRow(
                  title: s.testSites,
                  subtitle: s.testSitesHint,
                  value: '${o.testSites.length}',
                  onTap: _editTestSites,
                ),
              ],
            ),
          ],
        ),
      ),
      bottomNavigationBar: BottomActions(
        children: [
          FilledButton.icon(onPressed: _install, icon: const Icon(Icons.shield_outlined), label: Text(s.installVpn)),
        ],
      ),
    );
  }

  Future<void> _install() async {
    final store = StoreScope.read(context);
    final server = store.byId(widget.serverId);
    if (server == null) return;
    await store.put(server.copyWith(options: _options));
    if (!mounted) return;
    openScreen(context, InstallScreen(serverId: widget.serverId), replace: true);
  }

  Future<void> _editDomain() async {
    final s = AppStrings.of(context);
    final o = _options!;
    final values = await _promptFields(
      title: s.ownDomain,
      note: s.domainDialogNote,
      fields: [(s.domainLabel, o.domain), (s.emailLabel, o.email)],
    );
    if (values == null) return;
    final domain = values[0].trim().toLowerCase();
    if (domain.isNotEmpty && !InstallOptions.hostPattern.hasMatch(domain)) return;
    _update(o.copyWith(domain: domain, email: values[1].trim()));
  }

  Future<void> _editSni() async {
    final s = AppStrings.of(context);
    final o = _options!;
    final values = await _promptFields(
      title: s.camouflageSite,
      note: s.camouflageDialogNote,
      fields: [(s.domainLabel, o.realitySni == 'auto' ? '' : o.realitySni)],
    );
    if (values == null) return;
    final sni = values[0].trim().toLowerCase();
    if (sni.isNotEmpty && !InstallOptions.hostPattern.hasMatch(sni)) return;
    _update(o.copyWith(realitySni: sni.isEmpty ? 'auto' : sni));
  }

  Future<void> _addProfile() async {
    final s = AppStrings.of(context);
    final o = _options!;
    final values = await _promptFields(title: s.addProfile, note: s.profileNameInvalid, fields: [(s.profileNameLabel, '')]);
    final name = values?[0].trim() ?? '';
    if (!InstallOptions.profileNamePattern.hasMatch(name) || o.clients.contains(name)) return;
    _update(o.copyWith(clients: [...o.clients, name]));
  }

  Future<void> _editTestSites() async {
    final s = AppStrings.of(context);
    final o = _options!;
    final values = await _promptFields(
      title: s.testSites,
      note: s.testSitesDialogNote,
      fields: [(s.domainLabel, o.testSites.join(', '))],
    );
    if (values == null) return;
    final sites = values[0]
        .split(RegExp(r'[\s,;]+'))
        .map((e) => e.trim().toLowerCase().replaceFirst(RegExp(r'^[a-z]+://'), '').split(RegExp('[/:?#]')).first)
        .where(InstallOptions.hostPattern.hasMatch)
        .toSet()
        .toList();
    _update(o.copyWith(testSites: sites));
  }

  /// Shows a dialog with text fields; returns their values or `null` when cancelled.
  Future<List<String>?> _promptFields({
    required String title,
    required String note,
    required List<(String label, String initial)> fields,
  }) => showDialog<List<String>>(
    context: context,
    builder: (_) => _FieldsDialog(title: title, note: note, fields: fields),
  );
}

class _FieldsDialog extends StatefulWidget {
  const _FieldsDialog({required this.title, required this.note, required this.fields});

  final String title;
  final String note;
  final List<(String label, String initial)> fields;

  @override
  State<_FieldsDialog> createState() => _FieldsDialogState();
}

class _FieldsDialogState extends State<_FieldsDialog> {
  late final List<TextEditingController> _controllers = [
    for (final field in widget.fields) TextEditingController(text: field.$2),
  ];

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return AlertDialog(
      title: Text(widget.title, style: TextStyles.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.note, style: TextStyles.caption),
          for (var i = 0; i < widget.fields.length; i++) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _controllers[i],
              autofocus: i == 0,
              autocorrect: false,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(labelText: widget.fields[i].$1),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(s.cancel)),
        TextButton(
          onPressed: () => Navigator.pop(context, [for (final c in _controllers) c.text]),
          child: Text(s.save),
        ),
      ],
    );
  }
}
