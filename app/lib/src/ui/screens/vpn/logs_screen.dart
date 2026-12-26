import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_strings.dart';
import '../../../services/vpn_platform.dart';
import '../../../state/vpn_store.dart';
import '../../../theme/kitsune_theme.dart';
import '../../../theme/palette.dart';
import '../../widgets/common.dart';
import '../../widgets/diagnostics.dart';

/// Recent messages of the core.
class LogsScreen extends StatefulWidget {
  const LogsScreen({super.key});

  @override
  State<LogsScreen> createState() => _LogsScreenState();
}

class _LogsScreenState extends State<LogsScreen> {
  String _logs = '';
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => unawaited(_load()));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final logs = await VpnScope.read(context).platform.logs();
      if (mounted && logs != _logs) setState(() => _logs = logs);
    } on VpnException {
      _timer?.cancel();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final store = VpnScope.of(context);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: ScreenHeader(
                title: s.vpn.logs,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: s.copy,
                      onPressed: _logs.isEmpty ? null : () => unawaited(_copy()),
                      icon: const Icon(Icons.copy_rounded, color: Palette.textSecondary),
                    ),
                    IconButton(
                      tooltip: s.save,
                      onPressed: _logs.isEmpty ? null : () => unawaited(_save()),
                      icon: const Icon(Icons.download, color: Palette.textSecondary),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: SwitchRow(
                title: s.vpn.verboseLog,
                subtitle: s.vpn.verboseLogText,
                value: store.settings.verboseLog,
                onChanged: (on) => store.change({'verboseLog': on}),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                reverse: true,
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                child: SizedBox(
                  width: double.infinity,
                  child: SelectableText(
                    _logs.isEmpty ? s.vpn.noLogs : _logs,
                    style: TextStyles.mono.copyWith(fontSize: 11, height: 1.5),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _logs));
    if (mounted) showMessage(context, AppStrings.of(context).copied);
  }

  Future<void> _save() async {
    try {
      await VpnScope.read(context).platform.saveFile('kitsune-log.txt', _logs);
    } on VpnException catch (e) {
      if (mounted) showError(context, e);
    }
  }
}
