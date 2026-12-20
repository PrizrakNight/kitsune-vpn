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
/// Shows [error] as a red banner at the top of the screen, above open sheets and dialogs.
///
/// The banner hides after a while or when tapped; "Details" opens the connection stages or
/// the raw error text.
void showError(BuildContext context, Object error) {
  final s = AppStrings.of(context);
  final overlay = Overlay.of(context, rootOverlay: true);
  _currentError?.remove();
  late final OverlayEntry entry;
  void close() {
    if (_currentError != entry) return;
    entry.remove();
    _currentError = null;
  }

  entry = OverlayEntry(
    builder: (overlayContext) => _ErrorBanner(
      text: errorText(s, error),
      detailsLabel: s.details,
      onDetails: () {
        close();
        final stages = error is SshException ? error.stages : const <StageResult>[];
        if (stages.isNotEmpty) {
          showDiagnostics(overlayContext, stages);
        } else {
          _showRawError(overlayContext, s, error);
        }
      },
      onClose: close,
    ),
  );
  _currentError = entry;
  overlay.insert(entry);
  Timer(const Duration(seconds: 10), close);
}

OverlayEntry? _currentError;

void _showRawError(BuildContext context, AppStrings s, Object error) {
  final detail = error is SshException ? '${error.failure.name}: ${error.detail}' : '$error';
  unawaited(
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(s.details),
        content: SelectableText(detail, style: TextStyles.mono),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(s.close))],
      ),
    ),
  );
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.text, required this.detailsLabel, required this.onDetails, required this.onClose});

  final String text;
  final String detailsLabel;
  final VoidCallback onDetails;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: -1, end: 0),
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            builder: (context, value, child) => FractionalTranslation(translation: Offset(0, value), child: child),
            child: Material(
              color: const Color(0xFFB4232F),
              elevation: 8,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: onClose,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 2),
                        child: Icon(Icons.error_outline, color: Colors.white, size: 22),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(text, style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.4)),
                            TextButton(
                              onPressed: onDetails,
                              style: TextButton.styleFrom(
                                foregroundColor: Colors.white,
                                padding: EdgeInsets.zero,
                                minimumSize: const Size(0, 32),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: Text(detailsLabel, style: const TextStyle(fontWeight: FontWeight.w600)),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: onClose,
                        icon: const Icon(Icons.close, color: Colors.white, size: 20),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
