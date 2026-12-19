import '../models/security.dart';
import '../models/server.dart';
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

  Future<Map<String, Object?>> _invoke(SshConnection c, Server server, String command, [String? id]) =>
      RemoteScripts.runJson(c, RemoteScripts.security, [command, ?id], env: {'TRUSTED_KEYS': server.publicKeyBody});
}
