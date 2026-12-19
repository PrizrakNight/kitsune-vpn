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
  SecurityReport? _report;
  String? _error;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _audit());
  }

  Future<void> _audit() async {
    final store = StoreScope.read(context);
    final server = store.byId(widget.serverId);
    if (server == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final report = await widget.auditor.audit(server);
      await store.put(server.copyWith(securityScore: report.score));
      if (mounted) setState(() => _report = report);
    } on Object catch (e) {
      if (mounted) setState(() => _error = errorText(AppStrings.of(context), e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final server = StoreScope.of(context).byId(widget.serverId);
    final report = _report;

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _audit,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: [
              ScreenHeader(
                title: s.security,
                subtitle: '${server?.displayName ?? ''}${report != null && !_loading ? ' · ${s.checkedNow}' : ''}',
                trailing: IconButton(
                  tooltip: s.checkAgain,
                  onPressed: _loading ? null : _audit,
                  icon: const Icon(Icons.refresh, color: Palette.textSecondary),
                ),
              ),
              const SizedBox(height: 18),
              if (_loading && report == null)
                _Loading(text: s.auditing)
              else if (_error != null && report == null)
                InfoBanner(text: _error!, icon: Icons.error_outline, tone: Tone.danger)
              else if (report != null) ..._reportView(s, report),
            ],
          ),
        ),
      ),
      bottomNavigationBar: report == null
          ? null
          : BottomActions(
              children: [
                FilledButton.icon(
                  onPressed: report.fixable.isEmpty || _loading
                      ? null
                      : () => openScreen(context, FixWizardScreen(serverId: widget.serverId, report: report)),
                  icon: const Icon(Icons.auto_fix_high),
                  label: Text(report.fixable.isEmpty ? s.nothingToFix : s.fixIssues(report.fixable.length)),
                ),
              ],
            ),
    );
  }

  List<Widget> _reportView(AppStrings s, SecurityReport report) {
    final tone = toneForScore(report.score);
    final issues = report.issues;
    final tips = issues.where((c) => c.isTip).length;
    final passed = report.passed;
    return [
      KCard(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            ScoreRing(value: report.score / 100, color: tone.dot, label: '${report.score}', caption: '/ 100'),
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
                  Text(s.passedSummary(passed.length), style: TextStyles.caption),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 18),
      if (issues.isEmpty)
        InfoBanner(text: s.allGood, icon: Icons.verified_user_outlined, tone: Tone.success)
      else ...[
        SectionLabel(s.needsFixing),
        const SizedBox(height: 8),
        for (final check in issues) ...[
          _IssueCard(check: check),
          const SizedBox(height: 10),
        ],
      ],
      if (passed.isNotEmpty) ...[
        const SizedBox(height: 8),
        SectionLabel(s.passedSummary(passed.length)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final check in passed)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(color: Palette.surface, borderRadius: BorderRadius.circular(10)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.check, size: 14, color: Palette.success),
                    const SizedBox(width: 6),
                    Text(s.checkTitle(check), style: const TextStyle(fontSize: 12.5, color: Palette.textSecondary)),
                  ],
                ),
              ),
          ],
        ),
      ],
    ];
  }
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

class _Loading extends StatelessWidget {
  const _Loading({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 60),
    child: Column(
      children: [
        const CircularProgressIndicator(color: Palette.glow),
        const SizedBox(height: 18),
        Text(text, style: TextStyles.caption),
      ],
    ),
  );
}
