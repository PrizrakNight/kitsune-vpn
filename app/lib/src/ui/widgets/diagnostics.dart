import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../l10n/app_strings.dart';
import '../../services/ssh_client.dart';
import '../../theme/kitsune_theme.dart';
import '../../theme/palette.dart';
import '../error_text.dart';
import 'common.dart';

/// A "Diagnostics" button for [error], or nothing when there is nothing to show.
class DiagnosticsButton extends StatelessWidget {
  const DiagnosticsButton({super.key, required this.error});

  final Object? error;

  @override
  Widget build(BuildContext context) {
    final stages = switch (error) {
      SshException(:final stages) => stages,
      _ => const <StageResult>[],
    };
    if (stages.isEmpty) return const SizedBox.shrink();
    return TextButton.icon(
      onPressed: () => showDiagnostics(context, stages),
      icon: const Icon(Icons.troubleshoot, size: 18),
      label: Text(AppStrings.of(context).diagnostics),
    );
  }
}

/// Shows each connection stage with its result and duration.
void showDiagnostics(BuildContext context, List<StageResult> stages) {
  final s = AppStrings.of(context);
  unawaited(
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(s.diagnostics, style: TextStyles.title),
              const SizedBox(height: 4),
              Text(s.diagnosticsNote, style: TextStyles.caption),
              const SizedBox(height: 16),
              KCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                child: Column(children: [for (final stage in stages) _StageRow(stage)]),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _StageRow extends StatelessWidget {
  const _StageRow(this.result);

  final StageResult result;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final tone = result.ok ? Tone.success : Tone.danger;
    final seconds = result.elapsed.inMilliseconds / 1000;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(result.ok ? Icons.check_circle_outline : Icons.cancel_outlined, size: 22, color: tone.dot),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.connectStageName(result.stage), style: TextStyles.body.copyWith(color: Palette.text)),
                if (result.detail.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(result.detail, style: TextStyles.mono.copyWith(fontSize: 11.5, color: Palette.textMuted)),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text('${seconds.toStringAsFixed(seconds < 10 ? 1 : 0)} s', style: TextStyles.caption),
        ],
      ),
    );
  }
}

/// Shows [error] in a snack bar, with a link to the connection diagnostics when available.
void showError(BuildContext context, Object error) {
  final s = AppStrings.of(context);
  final stages = error is SshException ? error.stages : const <StageResult>[];
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(errorText(s, error)),
        duration: const Duration(seconds: 8),
        action: stages.isEmpty
            ? null
            : SnackBarAction(label: s.diagnostics, onPressed: () => showDiagnostics(context, stages)),
      ),
    );
}
