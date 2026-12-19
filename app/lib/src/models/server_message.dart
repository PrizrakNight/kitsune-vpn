/// Severity of a [ServerMessage].
enum MessageLevel { info, warn, error }

/// A coded message produced by the server scripts.
///
/// The app localizes it by [code] and [args]; [text] is the English fallback.
class ServerMessage {
  const ServerMessage({
    required this.level,
    required this.code,
    required this.text,
    this.args = const {},
  });

  factory ServerMessage.fromJson(Map<String, Object?> json) => ServerMessage(
    level: switch (json['level'] ?? json['status']) {
      'error' || 'fail' => MessageLevel.error,
      'warn' => MessageLevel.warn,
      _ => MessageLevel.info,
    },
    code: json['code'] as String? ?? '',
    text: json['text'] as String? ?? '',
    args: _stringMap(json['args']),
  );

  final MessageLevel level;
  final String code;
  final String text;
  final Map<String, String> args;

  Map<String, Object?> toJson() => {
    'level': level.name,
    'code': code,
    'text': text,
    'args': args,
  };
}

Map<String, String> _stringMap(Object? value) {
  if (value is! Map) return const {};
  return value.map((k, v) => MapEntry('$k', '${v ?? ''}'));
}
