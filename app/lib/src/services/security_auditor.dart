import 'dart:convert';

import '../models/security.dart';
import '../models/server.dart';
import '../util/shell.dart';
import 'remote_scripts.dart';
import 'server_access.dart';
import 'ssh_client.dart';

/// A risky fix was applied but a new connection failed; the server will roll it back.
class FixNotConfirmedException implements Exception {
  const FixNotConfirmedException(this.rollbackInSeconds);

  final int rollbackInSeconds;
}

/// Runs `kitsune-security.sh` on a server.
class SecurityAuditor {
  const SecurityAuditor({this.access = const ServerAccess()});

  final ServerAccess access;

  Future<SecurityReport> audit(Server server) =>
      _withConnection(server, (c) async => SecurityReport.fromJson(await _invoke(c, server, 'audit')));

  /// Applies fix [id]. Risky fixes are confirmed only after a fresh connection succeeds.
  Future<FixResult> apply(Server server, String id) async {
    final result = await _withConnection(
      server,
      (c) async => FixResult.fromJson(await _invoke(c, server, 'apply', id)),
    );
    if (!result.ok || !result.needsConfirm) return result;
    try {
      await _withConnection(server, (c) => _invoke(c, server, 'confirm', id));
    } on SshException {
      throw FixNotConfirmedException(result.rollbackIn);
    }
    return result;
  }

  Future<FixResult> undo(Server server, String id) =>
      _withConnection(server, (c) async => FixResult.fromJson(await _invoke(c, server, 'undo', id)));

  Future<T> _withConnection<T>(Server server, Future<T> Function(SshConnection) action) async {
    final connection = await access.connect(server);
    try {
      await connection.ensureRoot();
      return await action(connection);
    } finally {
      connection.close();
    }
  }

  Future<Map<String, Object?>> _invoke(SshConnection c, Server server, String command, [String? id]) async {
    const dir = RemoteScripts.workDir;
    await c.run('mkdir -p $dir && chmod 700 $dir');
    await c.upload('$dir/${RemoteScripts.security}', await RemoteScripts.load(RemoteScripts.security));
    final args = [command, ?id].map(shellQuote).join(' ');
    final trusted = shellQuote(server.publicKeyBody);
    final result = await c.run(
      'cd $dir && ${c.asRoot('env TRUSTED_KEYS=$trusted bash ${RemoteScripts.security} $args')}',
    );
    final output = result.stdout.trim().split('\n').lastWhere((l) => l.startsWith('{'), orElse: () => '');
    if (output.isEmpty) throw SshException(SshFailure.connectionLost, result.stderr);
    final decoded = jsonDecode(output);
    return decoded is Map<String, Object?> ? decoded : const {};
  }
}
