import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_strings.dart';
import '../../models/server.dart';
import '../../services/server_access.dart';
import '../../theme/kitsune_theme.dart';
import '../../theme/palette.dart';
import '../../util/platform_bridge.dart';
import '../config_text.dart';
import '../error_text.dart';
import '../widgets/common.dart';
import '../widgets/visuals.dart';

/// "No expiry", "Until 25 Dec 2026" or "Expired" for [client].
String validityText(BuildContext context, ClientProfile client) {
  final s = AppStrings.of(context);
  final expires = client.expires;
  if (!client.active) return s.expired;
  if (expires == null) return s.validityNever;
  return s.validUntil(MaterialLocalizations.of(context).formatMediumDate(expires));
}

/// A client's configs: copy in a chosen format, QR code, backup link and revoke.
class ClientSheet extends StatefulWidget {
  const ClientSheet({super.key, required this.client, required this.onRevoke});

  final ClientProfile client;
  final Future<void> Function() onRevoke;

  @override
  State<ClientSheet> createState() => _ClientSheetState();
}

class _ClientSheetState extends State<ClientSheet> {
  ConfigFormat _format = ConfigFormat.smart;
  bool _revoking = false;

  ClientProfile get _client => widget.client;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(_client.name, style: TextStyles.title),
            const SizedBox(height: 4),
            Text(
              validityText(context, _client),
              style: TextStyles.caption.copyWith(color: _client.active ? Palette.textMuted : Palette.dangerText),
            ),
            const SizedBox(height: 18),
            if (_client.active) ...[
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
                onPressed: () => _copy(configText(_client, _format), s.copied),
                icon: const Icon(Icons.copy_rounded),
                label: Text(s.copyConfig),
              ),
              const SizedBox(height: 10),
              Text(s.pasteHint, textAlign: TextAlign.center, style: TextStyles.caption),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _showQr,
                      icon: const Icon(Icons.qr_code_2),
                      label: Text(s.qrCode),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _client.hysteriaLink.isEmpty
                          ? () => showMessage(context, s.noBackup)
                          : () => _copy(_client.hysteriaLink, s.backupCopied),
                      icon: const Icon(Icons.bolt_outlined),
                      label: Text(s.backupLink),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],
            TextButton.icon(
              onPressed: _revoking ? null : _revoke,
              icon: _revoking
                  ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.block, color: Palette.danger),
              label: Text(s.revoke, style: const TextStyle(color: Palette.danger)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _copy(String text, String message) async {
    await copySensitive(text);
    if (mounted) showMessage(context, message);
  }

  void _showQr() {
    unawaited(
      showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(_client.name, style: TextStyles.title),
          content: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
            child: QrView(data: _client.vlessLink),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(AppStrings.of(context).close))],
        ),
      ),
    );
  }

  Future<void> _revoke() async {
    final s = AppStrings.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.revoke, style: TextStyles.title),
        content: Text(s.revokeConfirm(_client.name), style: TextStyles.body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(s.cancel)),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.revoke, style: const TextStyle(color: Palette.danger)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _revoking = true);
    try {
      await widget.onRevoke();
      navigator.pop();
      messenger.showSnackBar(SnackBar(content: Text(s.revoked)));
    } on Object catch (e) {
      if (mounted) {
        setState(() => _revoking = false);
        showMessage(context, errorText(s, e));
      }
    }
  }
}

enum _Validity { never, day, threeDays, month, custom }

/// Creates a client; pops with the new [ClientProfile].
class AddClientSheet extends StatefulWidget {
  const AddClientSheet({super.key, required this.onCreate});

  final Future<ClientProfile> Function(String name, DateTime? expires) onCreate;

  @override
  State<AddClientSheet> createState() => _AddClientSheetState();
}

class _AddClientSheetState extends State<AddClientSheet> {
  static const int _maxName = 40;

  final _name = TextEditingController();
  _Validity _validity = _Validity.never;
  DateTime? _customDate;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  DateTime? get _expires {
    final now = DateTime.now();
    return switch (_validity) {
      _Validity.never => null,
      _Validity.day => now.add(const Duration(days: 1)),
      _Validity.threeDays => now.add(const Duration(days: 3)),
      _Validity.month => now.add(const Duration(days: 30)),
      _Validity.custom =>
        _customDate == null ? null : DateTime(_customDate!.year, _customDate!.month, _customDate!.day, 23, 59, 59),
    };
  }

  bool get _valid {
    final name = _name.text.trim();
    return name.isNotEmpty && name.length <= _maxName && (_validity != _Validity.custom || _customDate != null);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final localizations = MaterialLocalizations.of(context);
    final labels = {
      _Validity.never: s.validityNever,
      _Validity.day: s.validityDay,
      _Validity.threeDays: s.validity3Days,
      _Validity.month: s.validity30Days,
      _Validity.custom: _customDate == null ? s.validityCustom : localizations.formatMediumDate(_customDate!),
    };
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(s.addClient, style: TextStyles.title),
            const SizedBox(height: 16),
            TextField(
              controller: _name,
              autofocus: true,
              maxLength: _maxName,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: s.clientNameLabel, hintText: s.clientNameHint),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            SectionLabel(s.validity),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final option in _Validity.values)
                  ChoiceChip(
                    label: Text(labels[option]!),
                    selected: _validity == option,
                    onSelected: _busy ? null : (_) => _select(option),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _busy || !_valid ? null : _create,
              child: _busy
                  ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(s.create),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _select(_Validity option) async {
    if (option != _Validity.custom) {
      setState(() => _validity = option);
      return;
    }
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _customDate ?? now.add(const Duration(days: 7)),
      firstDate: now,
      lastDate: DateTime(now.year + 5),
    );
    if (date == null || !mounted) return;
    setState(() {
      _customDate = date;
      _validity = _Validity.custom;
    });
  }

  Future<void> _create() async {
    final navigator = Navigator.of(context);
    setState(() => _busy = true);
    try {
      final client = await widget.onCreate(_name.text.trim(), _expires);
      navigator.pop(client);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showMessage(context, errorText(AppStrings.of(context), e));
    }
  }
}

/// Lets another phone manage the server by authorizing its access code; pops with `true`.
class AddDeviceDialog extends StatefulWidget {
  const AddDeviceDialog({super.key, required this.onAuthorize});

  final Future<void> Function(String code) onAuthorize;

  @override
  State<AddDeviceDialog> createState() => _AddDeviceDialogState();
}

class _AddDeviceDialogState extends State<AddDeviceDialog> {
  final _code = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return AlertDialog(
      title: Text(s.addDevice, style: TextStyles.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(s.addDeviceNote, style: TextStyles.caption),
          const SizedBox(height: 12),
          TextField(
            controller: _code,
            minLines: 3,
            maxLines: 5,
            autocorrect: false,
            enableSuggestions: false,
            style: TextStyles.mono.copyWith(fontSize: 12),
            decoration: InputDecoration(
              labelText: s.accessCode,
              errorText: _error,
              suffixIcon: IconButton(
                tooltip: s.pasteFromClipboard,
                icon: const Icon(Icons.content_paste),
                onPressed: _paste,
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: Text(s.cancel)),
        TextButton(
          onPressed: _busy ? null : _authorize,
          child: _busy
              ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(s.addDevice),
        ),
      ],
    );
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text != null) _code.text = data!.text!.trim();
  }

  Future<void> _authorize() async {
    final s = AppStrings.of(context);
    final code = _code.text.trim();
    if (!ServerAccess.isPublicKeyLine(code)) {
      setState(() => _error = s.accessCodeInvalid);
      return;
    }
    final navigator = Navigator.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onAuthorize(code);
      navigator.pop(true);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = errorText(s, e);
      });
    }
  }
}
