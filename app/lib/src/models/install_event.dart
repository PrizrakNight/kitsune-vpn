import 'dart:convert';

import 'server_message.dart';

/// Prefix of machine-readable lines printed by `kitsune-setup.sh`.
const String eventPrefix = '@@KITSUNE ';

/// An event emitted while the server is being set up.
sealed class InstallEvent {
  const InstallEvent();

  /// Parses an output line; returns `null` for lines that are not events.
  static InstallEvent? parse(String line) {
    if (!line.startsWith(eventPrefix)) return null;
    final Object? decoded;
    try {
      decoded = jsonDecode(line.substring(eventPrefix.length));
    } on FormatException {
      return null;
    }
    if (decoded is! Map<String, Object?>) return null;
    final json = decoded;
    final index = json['i'] as int? ?? 0;
    final id = json['id'] as String? ?? '';
    return switch (json['e']) {
      'step' => StepStarted(
        index: index,
        total: json['n'] as int? ?? 0,
        id: id,
        title: json['title'] as String? ?? id,
        skippable: json['skippable'] as bool? ?? false,
      ),
      'activity' => StepActivity(index: index, text: json['text'] as String? ?? ''),
      'ok' => StepFinished(index: index, id: id, seconds: json['sec'] as int? ?? 0, notes: _notes(json)),
      'skipped' => StepSkipped(index: index, id: id),
      'fail' => StepFailed(
        index: index,
        id: id,
        exitCode: json['code'] as int? ?? 1,
        skippable: json['skippable'] as bool? ?? false,
        notes: _notes(json),
        log: (json['log'] as List<Object?>? ?? const []).cast<String>(),
      ),
      'result' => InstallResult(summary: json['summary'] as Map<String, Object?>? ?? const {}),
      'done' => const InstallFinished(),
      _ => null,
    };
  }

  static List<ServerMessage> _notes(Map<String, Object?> json) =>
      (json['notes'] as List<Object?>? ?? const [])
          .whereType<Map<String, Object?>>()
          .map(ServerMessage.fromJson)
          .toList();
}

final class StepStarted extends InstallEvent {
  const StepStarted({
    required this.index,
    required this.total,
    required this.id,
    required this.title,
    required this.skippable,
  });

  final int index;
  final int total;
  final String id;
  final String title;
  final bool skippable;
}

final class StepActivity extends InstallEvent {
  const StepActivity({required this.index, required this.text});

  final int index;
  final String text;
}

final class StepFinished extends InstallEvent {
  const StepFinished({required this.index, required this.id, required this.seconds, required this.notes});

  final int index;
  final String id;
  final int seconds;
  final List<ServerMessage> notes;
}

final class StepSkipped extends InstallEvent {
  const StepSkipped({required this.index, required this.id});

  final int index;
  final String id;
}

final class StepFailed extends InstallEvent {
  const StepFailed({
    required this.index,
    required this.id,
    required this.exitCode,
    required this.skippable,
    required this.notes,
    required this.log,
  });

  final int index;
  final String id;
  final int exitCode;
  final bool skippable;
  final List<ServerMessage> notes;
  final List<String> log;

  /// The first error note, used as the headline of the failure.
  ServerMessage? get error {
    for (final note in notes) {
      if (note.level == MessageLevel.error) return note;
    }
    return null;
  }
}

final class InstallResult extends InstallEvent {
  const InstallResult({required this.summary});

  final Map<String, Object?> summary;
}

final class InstallFinished extends InstallEvent {
  const InstallFinished();
}

/// The event stream ended before the installer reported completion.
final class InstallInterrupted extends InstallEvent {
  const InstallInterrupted();
}
