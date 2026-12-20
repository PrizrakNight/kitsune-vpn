import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../l10n/app_strings.dart';
import '../../l10n/server_text.dart';
import '../../models/security.dart';
import '../../services/security_auditor.dart';
import '../../state/server_store.dart';
import '../../theme/kitsune_theme.dart';
import '../../theme/palette.dart';
import '../../util/platform_bridge.dart';
import '../error_text.dart';
import '../widgets/common.dart';
import 'security_result_screen.dart';

enum _Phase { idle, applying, applied, failed }

/// Walks through fixable issues one by one.
class FixWizardScreen extends StatefulWidget {
  const FixWizardScreen({
    super.key,
    required this.serverId,
    required this.report,
    this.auditor = const SecurityAuditor(),
  });

  final String serverId;
  final SecurityReport report;
  final SecurityAuditor auditor;

  @override
  State<FixWizardScreen> createState() => _FixWizardScreenState();
}

class _FixWizardScreenState extends State<FixWizardScreen> {
  /// Fixable issues in report order, except that a reboot always comes last: after it the
  /// server is unreachable for a while.
  late final List<SecurityCheck> _issues = [
    ...widget.report.fixable.where((c) => c.id != _rebootId),
    ...widget.report.fixable.where((c) => c.id == _rebootId),
  ];
  static const String _rebootId = 'reboot_required';
  final List<SecurityCheck> _applied = [];
  int _index = 0;
  _Phase _phase = _Phase.idle;
  String _resultText = '';
  bool _reconnecting = false;
  String _progress = '';

  SecurityCheck get _current => _issues[_index];
  bool get _isLast => _index == _issues.length - 1;

  Future<void> _apply() async {
    final s = AppStrings.of(context);
    final server = StoreScope.read(context).byId(widget.serverId);
    if (server == null) return;
    final check = _current;
    setState(() {
      _phase = _Phase.applying;
      _progress = '';
    });
    unawaited(showBackgroundTask(title: s.fixing, text: s.checkTitle(check)));
    try {
      final result = await widget.auditor.apply(
        server,
        check.id,
        onReconnecting: (value) {
          if (mounted) setState(() => _reconnecting = value);
        },
        onProgress: (line) {
          if (!mounted || line == _progress) return;
          setState(() => _progress = line);
          unawaited(showBackgroundTask(title: s.fixing, text: line));
        },
      );
      if (!mounted) return;
      setState(() {
        _phase = result.ok ? _Phase.applied : _Phase.failed;
        _resultText = s.fixResult(result);
        if (result.ok) _applied.add(_current);
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.failed;
        _resultText = errorText(s, e);
      });
    } finally {
      unawaited(stopBackgroundTask());
      if (mounted) setState(() => _reconnecting = false);
    }
  }

  @override
  void dispose() {
    if (_phase == _Phase.applying) unawaited(stopBackgroundTask());
    super.dispose();
  }

  void _next() {
    if (_isLast) {
      openScreen(
        context,
        SecurityResultScreen(serverId: widget.serverId, scoreBefore: widget.report.score, applied: _applied),
        replace: true,
      );
      return;
    }
    setState(() {
      _index++;
      _phase = _Phase.idle;
      _resultText = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final check = _current;
    final busy = _phase == _Phase.applying;

    return PopScope(
      canPop: !busy,
      child: Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: [
              ScreenHeader(title: s.fixing, subtitle: s.issueOf(_index + 1, _issues.length), leadingIcon: Icons.close),
              const SizedBox(height: 18),
              StepBar(colors: [for (var i = 0; i < _issues.length; i++) i <= _index ? Palette.accent : Palette.track]),
              const SizedBox(height: 22),
              Text(s.checkTitle(check), style: TextStyles.headline),
              const SizedBox(height: 8),
              StatusPill(label: '${s.severity(check.severity)} · ${s.area(check.area)}', tone: Tone.accent, dot: false),
              const SizedBox(height: 20),
              _Block(title: s.whyItMatters, text: s.checkDetail(check)),
              const SizedBox(height: 12),
              _Block(title: s.whatWeDo, text: s.fixDescription(check)),
              if (check.risky) ...[const SizedBox(height: 12), InfoBanner(text: s.safetyNote, icon: Icons.restore)],
              if (_resultText.isNotEmpty) ...[
                const SizedBox(height: 16),
                InfoBanner(
                  text: _resultText,
                  icon: _phase == _Phase.applied ? Icons.check_circle_outline : Icons.error_outline,
                  tone: _phase == _Phase.applied ? Tone.success : Tone.danger,
                ),
              ],
            ],
          ),
        ),
        bottomNavigationBar: BottomActions(
          children: switch (_phase) {
            _Phase.idle => [
              FilledButton(onPressed: _apply, child: Text(s.applyFix)),
              OutlinedButton(onPressed: _next, child: Text(_isLast ? s.seeResult : s.skip)),
            ],
            _Phase.applying => [
              if (_progress.isNotEmpty && !_reconnecting)
                Text(
                  _progress,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyles.mono.copyWith(fontSize: 12),
                ),
              FilledButton(
                onPressed: null,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                    const SizedBox(width: 12),
                    Flexible(
                      child: Text(
                        _reconnecting
                            ? s.reconnecting
                            : check.risky
                            ? s.verifyingAccess
                            : s.applying,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            _Phase.applied || _Phase.failed => [
              FilledButton(onPressed: _next, child: Text(_isLast ? s.seeResult : s.nextIssue)),
              if (_phase == _Phase.failed) OutlinedButton(onPressed: _apply, child: Text(s.retry)),
            ],
          },
        ),
      ),
    );
  }
}

class _Block extends StatelessWidget {
  const _Block({required this.title, required this.text});

  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => KCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionLabel(title),
        const SizedBox(height: 8),
        Text(text, style: TextStyles.body),
      ],
    ),
  );
}
