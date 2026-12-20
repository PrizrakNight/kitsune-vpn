import 'dart:convert';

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

/// Progress of a running audit.
sealed class AuditEvent {
  const AuditEvent();
}

/// The server reported one more check.
final class AuditCheckFound extends AuditEvent {
  const AuditCheckFound(this.check);

  final SecurityCheck check;
}

/// The audit is complete.
final class AuditFinished extends AuditEvent {
  const AuditFinished(this.report);

  final SecurityReport report;
}

/// Runs `kitsune-security.sh` on a server.
class SecurityAuditor {
  const SecurityAuditor({this.access = const ServerAccess()});

  static const Duration _pollInterval = Duration(seconds: 2);

  /// Wait after SSH refused the connection, so that retries do not extend OpenSSH's penalty.
  static const Duration _penaltyBackoff = Duration(seconds: 60);

  /// How long a fix keeps waiting for the server to become reachable again.
  static const Duration _reconnectTimeout = Duration(minutes: 15);

  final ServerAccess access;

  /// Audits the server, reporting each check as soon as the server finds it.
  Stream<AuditEvent> auditStream(Server server) async* {
    final connection = await _open(server);
    try {
      await RemoteScripts.upload(connection, [RemoteScripts.security]);
      final command = RemoteScripts.command(
        connection,
        RemoteScripts.security,
        ['audit'],
        env: {'STREAM': '1', 'TRUSTED_KEYS': server.publicKeyBody},
      );
      SecurityReport? report;
      await for (final line in connection.lines(command)) {
        final json = _decode(line);
        if (json == null) continue;
        if (json['check'] case final Map<String, Object?> check) {
          yield AuditCheckFound(SecurityCheck.fromJson(check));
        } else if (json['ok'] == true) {
          report = SecurityReport.fromJson(json);
        }
      }
      if (report == null) throw const SshException(SshFailure.connectionLost);
      yield AuditFinished(report);
    } finally {
      connection.close();
    }
  }

  Future<SecurityReport> audit(Server server) =>
      _withConnection(server, (c) async => SecurityReport.fromJson(await _invoke(c, server, 'audit', null)));

  /// Applies fix [id] in the background on the server and waits for its result.
  ///
  /// A dropped connection does not stop the fix: the server keeps working while this method
  /// reconnects, reporting `true` to [onReconnecting] meanwhile. Risky fixes are confirmed
  /// only after a fresh connection succeeds.
  ///
  /// While the fix runs, [onProgress] receives the last line it wrote, such as the package
  /// being installed.
  Future<FixResult> apply(
    Server server,
    String id, {
    void Function(bool reconnecting)? onReconnecting,
    void Function(String line)? onProgress,
  }) async {
    Object? startError;
    try {
      final started = await _withConnection(server, (c) => _invoke(c, server, 'start', id));
      if (started['ok'] != true && started['code'] != 'busy') return FixResult.fromJson(started);
    } on SshException catch (e) {
      startError = e;
    }

    final result = await _waitForResult(server, id, startError, onReconnecting, onProgress);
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

  Future<FixResult> _waitForResult(
    Server server,
    String id,
    Object? startError,
    void Function(bool reconnecting)? onReconnecting,
    void Function(String line)? onProgress,
  ) async {
    SshConnection? connection;
    DateTime? lostAt;
    try {
      while (true) {
        var delay = _pollInterval;
        try {
          final fresh = connection == null;
          connection ??= await _open(server);
          final status = await _invoke(connection, server, 'status', id, upload: fresh);
          if (lostAt != null) {
            lostAt = null;
            onReconnecting?.call(false);
          }
          switch (status['state']) {
            case 'running':
              final progress = status['progress'];
              if (progress is String && progress.isNotEmpty) onProgress?.call(progress);
            case 'done':
              return FixResult.fromJson(status['result'] as Map<String, Object?>? ?? const {});
            default:
              throw startError ?? const SshException(SshFailure.connectionLost);
          }
        } on SshException catch (e) {
          connection?.close();
          connection = null;
          if (!e.isTransient) rethrow;
          if (e.failure == SshFailure.sshRefused) delay = _penaltyBackoff;
          if (lostAt == null) {
            lostAt = DateTime.now();
            onReconnecting?.call(true);
          } else if (DateTime.now().difference(lostAt) > _reconnectTimeout) {
            rethrow;
          }
        }
        await Future<void>.delayed(delay);
      }
    } finally {
      connection?.close();
    }
  }

  Future<SshConnection> _open(Server server) async {
    final connection = await access.connect(server);
    try {
      await connection.ensureRoot();
      return connection;
    } on Object {
      connection.close();
      rethrow;
    }
  }

  Future<T> _withConnection<T>(Server server, Future<T> Function(SshConnection) action) async {
    final connection = await _open(server);
    try {
      return await action(connection);
    } finally {
      connection.close();
    }
  }

  Future<Map<String, Object?>> _invoke(
    SshConnection c,
    Server server,
    String command,
    String? id, {
    bool upload = true,
  }) => RemoteScripts.runJson(
    c,
    RemoteScripts.security,
    [command, ?id],
    env: {'TRUSTED_KEYS': server.publicKeyBody},
    uploadFirst: upload,
  );

  static Map<String, Object?>? _decode(String line) {
    if (!line.startsWith('{')) return null;
    try {
      final json = jsonDecode(line);
      return json is Map<String, Object?> ? json : null;
    } on FormatException {
      return null;
    }
  }
}
