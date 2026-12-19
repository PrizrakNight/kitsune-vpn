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

/// Score before and after the fix wizard, with undo for each applied fix.
class SecurityResultScreen extends StatefulWidget {
  const SecurityResultScreen({
    super.key,
    required this.serverId,
    required this.scoreBefore,
    required this.applied,
    this.auditor = const SecurityAuditor(),
  });

  final String serverId;
  final int scoreBefore;
  final List<SecurityCheck> applied;
  final SecurityAuditor auditor;

  @override
  State<SecurityResultScreen> createState() => _SecurityResultScreenState();
}

class _SecurityResultScreenState extends State<SecurityResultScreen> {
  final Set<String> _undone = {};
  final Set<String> _undoing = {};
  int? _scoreAfter;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reaudit());
  }

  Future<void> _reaudit() async {
    final store = StoreScope.read(context);
    final server = store.byId(widget.serverId);
    if (server == null) return;
    try {
      final report = await widget.auditor.audit(server);
      await store.put(server.copyWith(securityScore: report.score));
      if (mounted) setState(() => _scoreAfter = report.score);
    } on Object catch (e) {
      if (mounted) showMessage(context, errorText(AppStrings.of(context), e));
    }
  }

  Future<void> _undo(SecurityCheck check) async {
    final s = AppStrings.of(context);
    final server = StoreScope.read(context).byId(widget.serverId);
    if (server == null) return;
    setState(() => _undoing.add(check.id));
    try {
      final result = await widget.auditor.undo(server, check.id);
      if (!mounted) return;
      if (result.ok) {
        setState(() => _undone.add(check.id));
        showMessage(context, s.undone);
        await _reaudit();
      } else {
        showMessage(context, s.fixResult(result));
      }
    } on Object catch (e) {
      if (mounted) showMessage(context, errorText(s, e));
    } finally {
      if (mounted) setState(() => _undoing.remove(check.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final after = _scoreAfter;
    final tone = toneForScore(after ?? widget.scoreBefore);

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 40, 20, 24),
          children: [
            Center(
              child: after == null
                  ? const SizedBox.square(dimension: 120, child: CircularProgressIndicator(color: Palette.glow))
                  : ScoreRing(
                      value: after / 100,
                      color: tone.dot,
                      label: '$after',
                      caption: '/ 100',
                      size: 140,
                      stroke: 10,
                    ),
            ),
            const SizedBox(height: 22),
            Text(
              tone == Tone.success ? s.serverProtected : s.serverImproved,
              textAlign: TextAlign.center,
              style: TextStyles.title,
            ),
            if (after != null) ...[
              const SizedBox(height: 6),
              Text(s.scoreChange(widget.scoreBefore, after), textAlign: TextAlign.center, style: TextStyles.caption),
            ],
            const SizedBox(height: 26),
            SectionLabel(s.changes),
            const SizedBox(height: 8),
            if (widget.applied.isEmpty)
              Text(s.noChanges, style: TextStyles.caption)
            else
              RowGroup(
                children: [
                  for (final check in widget.applied)
                    SettingRow(
                      title: s.checkTitle(check),
                      subtitle: s.fixDescription(check),
                      trailing: _undone.contains(check.id)
                          ? Text(s.undone, style: TextStyles.caption)
                          : _undoing.contains(check.id)
                          ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : TextButton(onPressed: () => _undo(check), child: Text(s.undo)),
                    ),
                ],
              ),
          ],
        ),
      ),
      bottomNavigationBar: BottomActions(
        children: [FilledButton(onPressed: () => Navigator.of(context).pop(), child: Text(s.done))],
      ),
    );
  }
}
