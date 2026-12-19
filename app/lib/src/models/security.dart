/// Severity of a security issue.
enum Severity { high, mid, low }

/// One check reported by `kitsune-security.sh audit`.
class SecurityCheck {
  const SecurityCheck({
    required this.id,
    required this.isIssue,
    required this.severity,
    required this.area,
    required this.fixable,
    required this.risky,
    required this.title,
    required this.detail,
    required this.args,
  });

  factory SecurityCheck.fromJson(Map<String, Object?> json) => SecurityCheck(
    id: json['id'] as String? ?? '',
    isIssue: json['status'] == 'issue',
    severity: Severity.values.asNameMap()[json['severity']] ?? Severity.low,
    area: json['area'] as String? ?? '',
    fixable: json['fixable'] as bool? ?? false,
    risky: json['risky'] as bool? ?? false,
    title: json['title'] as String? ?? '',
    detail: json['detail'] as String? ?? '',
    args: (json['args'] as Map<String, Object?>? ?? const {}).map((k, v) => MapEntry(k, '${v ?? ''}')),
  );

  final String id;
  final bool isIssue;
  final Severity severity;
  final String area;
  final bool fixable;

  /// Whether the fix touches SSH access or the firewall and needs confirmation.
  final bool risky;
  final String title;
  final String detail;
  final Map<String, String> args;

  /// Advice that cannot be fixed automatically.
  bool get isTip => isIssue && !fixable;
}

/// Result of `kitsune-security.sh audit`.
class SecurityReport {
  const SecurityReport({required this.score, required this.checks});

  factory SecurityReport.fromJson(Map<String, Object?> json) => SecurityReport(
    score: json['score'] as int? ?? 0,
    checks: (json['checks'] as List<Object?>? ?? const [])
        .whereType<Map<String, Object?>>()
        .map(SecurityCheck.fromJson)
        .toList(),
  );

  final int score;
  final List<SecurityCheck> checks;

  List<SecurityCheck> get issues {
    final list = checks.where((c) => c.isIssue).toList();
    list.sort((a, b) {
      if (a.fixable != b.fixable) return a.fixable ? -1 : 1;
      return a.severity.index.compareTo(b.severity.index);
    });
    return list;
  }

  List<SecurityCheck> get passed => checks.where((c) => !c.isIssue).toList();

  List<SecurityCheck> get fixable => issues.where((c) => c.fixable).toList();
}

/// Result of `apply`, `confirm` or `undo`.
class FixResult {
  const FixResult({
    required this.ok,
    required this.code,
    required this.message,
    required this.needsConfirm,
    required this.rollbackIn,
    required this.args,
  });

  factory FixResult.fromJson(Map<String, Object?> json) => FixResult(
    ok: json['ok'] as bool? ?? false,
    code: json['code'] as String? ?? '',
    message: (json['message'] ?? json['error']) as String? ?? '',
    needsConfirm: json['needs_confirm'] as bool? ?? false,
    rollbackIn: json['rollback_in'] as int? ?? 0,
    args: (json['args'] as Map<String, Object?>? ?? const {}).map((k, v) => MapEntry(k, '${v ?? ''}')),
  );

  final bool ok;
  final String code;
  final String message;
  final bool needsConfirm;
  final int rollbackIn;
  final Map<String, String> args;
}
