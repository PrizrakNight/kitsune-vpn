import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../l10n/app_strings.dart';
import '../../l10n/server_text.dart';
import '../../models/security.dart';
import '../../services/security_auditor.dart';
import '../../state/server_store.dart';
import '../../theme/kitsune_theme.dart';
import '../../theme/palette.dart';
import '../error_text.dart';
import '../widgets/common.dart';
import '../widgets/diagnostics.dart';
import '../widgets/visuals.dart';
import 'fix_wizard_screen.dart';

/// Security audit of a server.
class SecurityScreen extends StatefulWidget {
  const SecurityScreen({super.key, required this.serverId, this.auditor = const SecurityAuditor()});

  final String serverId;
  final SecurityAuditor auditor;

  @override
  State<SecurityScreen> createState() => _SecurityScreenState();
}

class _SecurityScreenState extends State<SecurityScreen> {
  /// Pause between checks appearing on screen, so they come in one by one.
  static const Duration _revealInterval = Duration(milliseconds: 140);

  final List<SecurityCheck> _shown = [];
  final List<SecurityCheck> _queue = [];
  StreamSubscription<AuditEvent>? _subscription;
  Timer? _revealTimer;
  SecurityReport? _pendingReport;
  SecurityReport? _report;
  String? _error;
  Object? _errorObject;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _audit());
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    _revealTimer?.cancel();
    super.dispose();
  }

  Future<void> _audit() async {
    final store = StoreScope.read(context);
    final server = store.byId(widget.serverId);
    if (server == null || _loading) return;
    await _subscription?.cancel();
    _revealTimer?.cancel();
    setState(() {
      _loading = true;
      _error = null;
      _report = null;
      _pendingReport = null;
      _shown.clear();
      _queue.clear();
    });
    _revealTimer = Timer.periodic(_revealInterval, (_) => _revealNext());
    final done = Completer<void>();
    _subscription = widget.auditor
        .auditStream(server)
        .listen(
          (event) async {
            switch (event) {
              case AuditCheckFound(:final check):
                _queue.add(check);
              case AuditFinished(:final report):
                _pendingReport = report;
                await store.put(server.copyWith(securityScore: report.score));
            }
          },
          onError: (Object e) {
            _revealTimer?.cancel();
            if (mounted) {
              setState(() {
                _loading = false;
                _error = errorText(AppStrings.of(context), e);
              });
            }
            if (!done.isCompleted) done.complete();
          },
          onDone: () {
            if (!done.isCompleted) done.complete();
          },
        );
    return done.future;
  }

  void _revealNext() {
    if (!mounted) return;
    if (_queue.isNotEmpty) {
      setState(() => _shown.add(_queue.removeAt(0)));
    } else if (_pendingReport != null) {
      _revealTimer?.cancel();
      setState(() {
        _report = _pendingReport;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final server = StoreScope.of(context).byId(widget.serverId);
    final report = _report;
    final issues = report?.issues ?? _shown.where((c) => c.isIssue).toList();
    final passed = report?.passed ?? _shown.where((c) => !c.isIssue).toList();

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _audit,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: [
              ScreenHeader(
                title: s.security,
                subtitle: '${server?.displayName ?? ''}${report != null ? ' · ${s.checkedNow}' : ''}',
                trailing: IconButton(
                  tooltip: s.checkAgain,
                  onPressed: _loading ? null : _audit,
                  icon: const Icon(Icons.refresh, color: Palette.textSecondary),
                ),
              ),
              const SizedBox(height: 18),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 400),
                child: report != null
                    ? _ScoreCard(key: const ValueKey('score'), report: report)
                    : _error != null
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          InfoBanner(text: _error!, icon: Icons.error_outline, tone: Tone.danger),
                          DiagnosticsButton(error: _errorObject),
                        ],
                      )
                    : _ScanningCard(key: const ValueKey('scan'), found: _shown.length),
              ),
              const SizedBox(height: 18),
              if (report != null && issues.isEmpty)
                InfoBanner(text: s.allGood, icon: Icons.verified_user_outlined, tone: Tone.success),
              if (issues.isNotEmpty) ...[
                SectionLabel(s.needsFixing),
                const SizedBox(height: 8),
                for (final check in issues)
                  AppearIn(
                    key: ValueKey('issue-${check.id}'),
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _IssueCard(check: check),
                    ),
                  ),
              ],
              if (passed.isNotEmpty) ...[
                const SizedBox(height: 8),
                SectionLabel(s.passedSummary(passed.length)),
                const SizedBox(height: 8),
                KCard(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  child: Column(
                    children: [
                      for (final check in passed)
                        AppearIn(
                          key: ValueKey('ok-${check.id}'),
                          child: _PassedRow(check: check),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      bottomNavigationBar: report == null
          ? null
          : BottomActions(
              children: [
                FilledButton.icon(
                  onPressed: report.fixable.isEmpty
                      ? null
                      : () => openScreen(context, FixWizardScreen(serverId: widget.serverId, report: report)),
                  icon: const Icon(Icons.auto_fix_high),
                  label: Text(report.fixable.isEmpty ? s.nothingToFix : s.fixIssues(report.fixable.length)),
                ),
              ],
            ),
    );
  }
}

class _ScoreCard extends StatelessWidget {
  const _ScoreCard({super.key, required this.report});

  final SecurityReport report;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final tone = toneForScore(report.score);
    final issues = report.issues;
    final tips = issues.where((c) => c.isTip).length;
    return KCard(
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: report.score / 100),
            duration: const Duration(milliseconds: 900),
            curve: Curves.easeOutCubic,
            builder: (context, value, _) =>
                ScoreRing(value: value, color: tone.dot, label: '${(value * 100).round()}', caption: '/ 100'),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StatusPill(
                  label: switch (tone) {
                    Tone.success => s.riskLow,
                    Tone.warning => s.riskMedium,
                    _ => s.riskHigh,
                  },
                  tone: tone,
                ),
                const SizedBox(height: 10),
                Text(s.issuesSummary(issues.length - tips, tips), style: TextStyles.body),
                const SizedBox(height: 4),
                Text(s.passedSummary(report.passed.length), style: TextStyles.caption),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ScanningCard extends StatelessWidget {
  const _ScanningCard({super.key, required this.found});

  final int found;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return KCard(
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          const SizedBox.square(dimension: 44, child: CircularProgressIndicator(strokeWidth: 3, color: Palette.glow)),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.auditing, style: TextStyles.cardTitle),
                const SizedBox(height: 4),
                Text(s.checksDone(found), style: TextStyles.caption),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PassedRow extends StatelessWidget {
  const _PassedRow({required this.check});

  final SecurityCheck check;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(color: Tone.success.background, borderRadius: BorderRadius.circular(11)),
          child: const Icon(Icons.verified_user_outlined, size: 20, color: Palette.success),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Text(
            AppStrings.of(context).checkTitle(check),
            style: TextStyles.body.copyWith(fontSize: 15, color: Palette.text),
          ),
        ),
      ],
    ),
  );
}

class _IssueCard extends StatelessWidget {
  const _IssueCard({required this.check});

  final SecurityCheck check;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final tone = check.isTip
        ? Tone.neutral
        : switch (check.severity) {
            Severity.high => Tone.danger,
            Severity.mid => Tone.warning,
            Severity.low => Tone.accent,
          };
    return KCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 4,
            height: 40,
            decoration: BoxDecoration(color: tone.dot, borderRadius: BorderRadius.circular(2)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(s.checkTitle(check), style: TextStyles.cardTitle.copyWith(fontSize: 15))),
                    const SizedBox(width: 8),
                    StatusPill(label: s.severity(check.severity), tone: tone, dot: false),
                  ],
                ),
                const SizedBox(height: 6),
                Text(s.checkDetail(check), style: TextStyles.caption),
                const SizedBox(height: 6),
                Text(s.area(check.area).toUpperCase(), style: TextStyles.sectionLabel.copyWith(fontSize: 10)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
