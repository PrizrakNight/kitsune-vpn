import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_strings.dart';
import '../../../models/vpn_profile.dart';
import '../../../services/subscription_client.dart';
import '../../../services/vpn_platform.dart';
import '../../../state/vpn_store.dart';
import '../../../theme/kitsune_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/diagnostics.dart';
import 'profile_edit_screen.dart';

/// Adds profiles from links, QR codes, files, subscriptions or by hand.
class ImportScreen extends StatefulWidget {
  const ImportScreen({super.key, this.text = ''});

  /// Link or config to start with.
  final String text;

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  late final TextEditingController _text = TextEditingController(text: widget.text);
  final TextEditingController _name = TextEditingController();
  ImportResult _result = const ImportResult([], 0);
  Timer? _delay;
  bool _busy = false;

  String get _input => _text.text.trim();
  bool get _isSubscription =>
      _result.profiles.isEmpty && SubscriptionClient.isAllowed(_input) && !_input.contains('\n');

  @override
  void initState() {
    super.initState();
    _text.addListener(_onChanged);
    if (widget.text.isNotEmpty) _onChanged();
  }

  @override
  void dispose() {
    _delay?.cancel();
    _text.dispose();
    _name.dispose();
    super.dispose();
  }

  void _onChanged() {
    _delay?.cancel();
    _delay = Timer(const Duration(milliseconds: 250), () => unawaited(_read()));
  }

  Future<void> _read() async {
    final input = _input;
    ImportResult result;
    try {
      result = input.isEmpty ? const ImportResult([], 0) : await VpnScope.read(context).read(input);
    } on VpnException {
      result = const ImportResult([], 0);
    }
    if (!mounted || input != _input) return;
    setState(() => _result = result);
    if (result.profiles.length == 1) _name.text = result.profiles.first['name'] as String? ?? '';
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final profiles = [for (final fields in _result.profiles) VpnProfile(id: '', fields: fields)];
    final single = profiles.length == 1 ? profiles.first : null;
    final readable = profiles.isNotEmpty || _isSubscription;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          children: [
            ScreenHeader(title: s.vpn.addConfig),
            const SizedBox(height: 14),
            Text(s.vpn.importHint, style: TextStyles.body),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(child: _Source(Icons.content_paste, s.vpn.paste, _paste)),
                const SizedBox(width: 10),
                Expanded(child: _Source(Icons.qr_code_scanner, s.vpn.scan, () => _take((p) => p.scanQr()))),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: _Source(Icons.image_outlined, s.vpn.fromImage, () => _take((p) => p.readQrImage()))),
                const SizedBox(width: 10),
                Expanded(child: _Source(Icons.description_outlined, s.vpn.fromFile, () => _take((p) => p.readFile()))),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _text,
              minLines: 3,
              maxLines: 6,
              autocorrect: false,
              enableSuggestions: false,
              style: TextStyles.mono,
              decoration: InputDecoration(labelText: s.vpn.linkOrConfig, alignLabelWithHint: true),
            ),
            const SizedBox(height: 14),
            if (_input.isNotEmpty && !readable)
              InfoBanner(
                tone: Tone.warning,
                icon: Icons.help_outline,
                text: _input.startsWith('http://') ? s.vpn.httpsOnly : s.vpn.notRecognized,
              )
            else if (_isSubscription)
              InfoBanner(icon: Icons.list_alt, text: s.vpn.isSubscription)
            else if (single != null) ...[
              KCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(single.summary, style: TextStyles.cardTitle),
                    if (!single.isCustom) ...[
                      const SizedBox(height: 4),
                      Text('${single.address}:${single.port}', style: TextStyles.mono),
                    ],
                  ],
                ),
              ),
              if (single.needsPin) ...[
                const SizedBox(height: 10),
                InfoBanner(tone: Tone.warning, icon: Icons.warning_amber, text: s.vpn.errorNeedsPin),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: _name,
                decoration: InputDecoration(labelText: s.vpn.name),
              ),
            ] else if (profiles.isNotEmpty)
              InfoBanner(icon: Icons.done_all, text: s.vpn.found(profiles.length, _result.skipped)),
            if (readable) ...[
              const SizedBox(height: 10),
              Text(s.vpn.foreignWarning, style: TextStyles.caption),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _busy ? null : () => unawaited(_add(connect: single != null && !single.needsPin)),
                child: _busy
                    ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : Text(single != null && !single.needsPin ? s.vpn.addAndConnect : s.vpn.add),
              ),
              if (single != null && !single.needsPin) ...[
                const SizedBox(height: 10),
                OutlinedButton(onPressed: _busy ? null : () => unawaited(_add()), child: Text(s.vpn.onlyAdd)),
              ],
            ],
            const SizedBox(height: 10),
            TextButton(
              onPressed: () => openScreen(context, const ProfileEditScreen(), replace: true),
              child: Text(s.vpn.enterByHand),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text != null) _text.text = data!.text!;
  }

  Future<void> _take(Future<String?> Function(VpnPlatform platform) source) async {
    final s = AppStrings.of(context);
    try {
      final text = await source(VpnScope.read(context).platform);
      if (text != null) {
        _text.text = text;
      } else if (mounted) {
        showMessage(context, s.vpn.nothingRead);
      }
    } on VpnException catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _add({bool connect = false}) async {
    final s = AppStrings.of(context);
    final store = VpnScope.read(context);
    setState(() => _busy = true);
    try {
      final int count;
      if (_isSubscription) {
        count = await store.addSubscription(_input);
      } else {
        final profiles = [..._result.profiles];
        if (profiles.length == 1) profiles[0] = {...profiles[0], 'name': _name.text.trim()};
        final ids = store.add(profiles);
        count = ids.length;
        if (connect) {
          store.setPrimary(ids.single);
          if (!store.status.isOn) await store.connect();
        }
      }
      if (!mounted) return;
      showMessage(context, s.vpn.added(count));
      Navigator.of(context).pop();
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showError(context, e);
    }
  }
}

class _Source extends StatelessWidget {
  const _Source(this.icon, this.label, this.onPressed);

  final IconData icon;
  final String label;
  final Future<void> Function() onPressed;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: () => unawaited(onPressed()),
    style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10)),
    icon: Icon(icon, size: 18),
    label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
  );
}
