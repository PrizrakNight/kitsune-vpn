import 'dart:convert';

import 'package:flutter/services.dart';

import '../util/shell.dart';
import 'ssh_client.dart';

/// A server script answered with `{"ok": false}`.
class RemoteScriptException implements Exception {
  const RemoteScriptException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'RemoteScriptException($code: $message)';
}

/// Server scripts bundled from the repository's `server/` directory.
abstract final class RemoteScripts {
  static const String _assetDir = 'assets/server';

  /// Working directory on the server, relative to the SSH user's home.
  static const String workDir = 'kitsune';

  static const String setup = 'kitsune-setup.sh';
  static const String clients = 'kitsune-clients.sh';
  static const String security = 'kitsune-security.sh';
  static const String authorizeKey = 'kitsune-authorize-key.sh';

  static Future<String> load(String name) => rootBundle.loadString('$_assetDir/$name');

  /// Uploads [names] into [workDir], creating it if needed.
  static Future<void> upload(SshConnection connection, List<String> names) async {
    await connection.run('mkdir -p $workDir && chmod 700 $workDir');
    for (final name in names) {
      await connection.upload('$workDir/$name', await load(name));
    }
  }

  /// Uploads [script], runs it as root with [args] and returns its last JSON line.
  ///
  /// The connection must have passed [SshConnection.ensureRoot].
  static Future<Map<String, Object?>> runJson(
    SshConnection connection,
    String script,
    List<String> args, {
    Map<String, String> env = const {},
    bool uploadFirst = true,
  }) async {
    if (uploadFirst) await upload(connection, [script]);
    final result = await connection.run(command(connection, script, args, env: env));
    final line = result.stdout.trim().split('\n').lastWhere((l) => l.startsWith('{'), orElse: () => '');
    if (line.isEmpty) throw SshException(SshFailure.connectionLost, result.stderr);
    final decoded = jsonDecode(line);
    return decoded is Map<String, Object?> ? decoded : const {};
  }

  /// Shell command that runs [script] from [workDir] as root.
  static String command(
    SshConnection connection,
    String script,
    List<String> args, {
    Map<String, String> env = const {},
  }) {
    final invocation = [
      'env',
      for (final e in env.entries) '${e.key}=${shellQuote(e.value)}',
      'bash',
      script,
      ...args.map(shellQuote),
    ].join(' ');
    return 'cd $workDir && ${connection.asRoot(invocation)}';
  }

  /// Like [runJson], but throws [RemoteScriptException] when the script reports a failure.
  static Future<Map<String, Object?>> runJsonOk(SshConnection connection, String script, List<String> args) async {
    final json = await runJson(connection, script, args);
    if (json['ok'] != true) {
      throw RemoteScriptException(json['code'] as String? ?? '', json['error'] as String? ?? '');
    }
    return json;
  }
}
