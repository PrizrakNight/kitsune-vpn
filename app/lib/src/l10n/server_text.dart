import '../models/security.dart';
import '../models/server_message.dart';
import 'app_strings.dart';

/// Localizes coded messages produced by the server scripts.
extension ServerText on AppStrings {
  String stepTitle(String id, String fallback) => stepTitles[id] ?? fallback;

  String note(ServerMessage message) => _render(noteTemplates, message.code, message.args, message.text);

  String verify(ServerMessage message) => _render(verifyTemplates, message.code, message.args, message.text);

  String checkTitle(SecurityCheck check) => check.isIssue
      ? _render(checkIssueTitles, check.id, check.args, check.title)
      : _render(checkOkTitles, check.id, check.args, check.title);

  String checkDetail(SecurityCheck check) => _render(checkIssueDetails, check.id, check.args, check.detail);

  String fixDescription(SecurityCheck check) => fixDescriptions[check.id] ?? '';

  String fixResult(FixResult result) => _render(fixResults, result.code, result.args, result.message);

  String severity(Severity value) => switch (value) {
    Severity.high => severityHigh,
    Severity.mid => severityMid,
    Severity.low => severityLow,
  };

  String area(String id) => areaNames[id] ?? id;

  String _render(Map<String, String> templates, String code, Map<String, String> args, String fallback) {
    final template = templates[code];
    return template == null ? fallback : AppStrings.format(template, args);
  }
}
