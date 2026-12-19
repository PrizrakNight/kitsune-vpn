import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_strings.dart';
import '../../services/server_access.dart';
import '../../state/server_store.dart';
import '../../theme/kitsune_theme.dart';
import '../../theme/palette.dart';
import '../error_text.dart';
import '../widgets/common.dart';
import 'install_options_screen.dart';

enum _Method { password, key }

/// Step 1 of adding a server: address and credentials.
class AddServerScreen extends StatefulWidget {
  const AddServerScreen({super.key, this.access = const ServerAccess()});

  final ServerAccess access;

  @override
  State<AddServerScreen> createState() => _AddServerScreenState();
}

class _AddServerScreenState extends State<AddServerScreen> {
  final _formKey = GlobalKey<FormState>();
  final _host = TextEditingController();
  final _port = TextEditingController(text: '22');
  final _user = TextEditingController(text: 'root');
  final _password = TextEditingController();
  final _privateKey = TextEditingController();
  final _passphrase = TextEditingController();

  _Method _method = _Method.password;
  bool _obscure = true;
  AccessStage? _stage;

  bool get _busy => _stage != null;

  @override
  void dispose() {
    for (final c in [_host, _port, _user, _password, _privateKey, _passphrase]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: [
              ScreenHeader(title: s.newServer, subtitle: s.stepAccess),
              const SizedBox(height: 18),
              const StepBar(colors: [Palette.accent, Palette.track]),
              const SizedBox(height: 22),
              _field(
                controller: _host,
                label: s.hostLabel,
                keyboard: TextInputType.url,
                mono: true,
                validator: _required,
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _field(
                      controller: _port,
                      label: s.portLabel,
                      keyboard: TextInputType.number,
                      mono: true,
                      validator: _validatePort,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _field(controller: _user, label: s.userLabel, mono: true, validator: _required),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text(s.signInMethod, style: TextStyles.caption.copyWith(fontSize: 13, color: Palette.textSecondary)),
              const SizedBox(height: 10),
              SegmentedPicker<_Method>(
                values: _Method.values,
                selected: _method,
                labelOf: (m) => m == _Method.password ? s.methodPassword : s.methodKey,
                onChanged: _busy ? (_) {} : (m) => setState(() => _method = m),
              ),
              const SizedBox(height: 16),
              if (_method == _Method.password) ...[
                _field(
                  controller: _password,
                  label: s.passwordLabel,
                  obscure: _obscure,
                  validator: _required,
                  suffix: IconButton(
                    tooltip: s.passwordLabel,
                    icon: Icon(
                      _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                      color: Palette.textMuted,
                    ),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                ),
                const SizedBox(height: 12),
                InfoBanner(text: s.passwordNote, icon: Icons.key_outlined),
              ] else ...[
                _field(
                  controller: _privateKey,
                  label: s.privateKeyLabel,
                  hint: s.privateKeyHint,
                  mono: true,
                  maxLines: 5,
                  validator: _required,
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _busy ? null : _pasteKey,
                    icon: const Icon(Icons.content_paste, size: 18),
                    label: Text(s.pasteFromClipboard),
                  ),
                ),
                _field(controller: _passphrase, label: s.passphraseLabel, obscure: true),
                const SizedBox(height: 12),
                InfoBanner(text: s.keyNote, icon: Icons.lock_outline),
              ],
            ],
          ),
        ),
      ),
      bottomNavigationBar: BottomActions(
        children: [
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: _busy
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      ),
                      const SizedBox(width: 12),
                      Flexible(child: Text(_stageText(s), overflow: TextOverflow.ellipsis)),
                    ],
                  )
                : Text(s.checkAndContinue),
          ),
        ],
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    String? hint,
    TextInputType? keyboard,
    bool obscure = false,
    bool mono = false,
    int maxLines = 1,
    Widget? suffix,
    FormFieldValidator<String>? validator,
  }) => TextFormField(
    controller: controller,
    enabled: !_busy,
    keyboardType: keyboard,
    obscureText: obscure,
    maxLines: obscure ? 1 : maxLines,
    autocorrect: false,
    enableSuggestions: false,
    enableIMEPersonalizedLearning: false,
    validator: validator,
    style: TextStyle(
      fontFamily: mono ? Fonts.mono : null,
      fontSize: mono && maxLines > 1 ? 12 : 15,
      color: Palette.text,
    ),
    decoration: InputDecoration(labelText: label, hintText: hint, suffixIcon: suffix),
  );

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? AppStrings.of(context).fieldRequired : null;

  String? _validatePort(String? value) {
    final port = int.tryParse(value?.trim() ?? '');
    return port == null || port < 1 || port > 65535 ? AppStrings.of(context).invalidPort : null;
  }

  String _stageText(AppStrings s) => switch (_stage) {
    AccessStage.installingKey => s.installingAccessKey,
    AccessStage.verifyingKey => s.verifyingKey,
    _ => s.connecting,
  };

  Future<void> _pasteKey() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || text.isEmpty) return;
    _privateKey.text = text.trim();
    await Clipboard.setData(const ClipboardData(text: ''));
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final store = StoreScope.read(context);
    setState(() => _stage = AccessStage.connecting);
    try {
      void onStage(AccessStage stage) {
        if (mounted) setState(() => _stage = stage);
      }

      final host = _host.text.trim();
      final port = int.parse(_port.text.trim());
      final user = _user.text.trim();
      final server = _method == _Method.password
          ? await widget.access.addWithPassword(
              host: host,
              port: port,
              username: user,
              password: _password.text,
              onStage: onStage,
            )
          : await widget.access.addWithKey(
              host: host,
              port: port,
              username: user,
              privateKeyPem: '${_privateKey.text.trim()}\n',
              passphrase: _passphrase.text,
              onStage: onStage,
            );
      _password.clear();
      await store.put(server);
      if (!mounted) return;
      openScreen(context, InstallOptionsScreen(serverId: server.id), replace: true);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _stage = null);
      showMessage(context, errorText(AppStrings.of(context), e));
    }
  }
}
