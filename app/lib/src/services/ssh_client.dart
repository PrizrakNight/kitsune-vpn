import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';

import '../util/shell.dart';

/// Why an SSH operation failed.
enum SshFailure { unreachable, timeout, authFailed, keyInvalid, hostKeyChanged, needsRoot, keyRejected, connectionLost }

/// An SSH error with a machine-readable [failure] kind.
class SshException implements Exception {
  const SshException(this.failure, [this.detail = '']);

  final SshFailure failure;
  final String detail;

  @override
  String toString() => 'SshException(${failure.name}${detail.isEmpty ? '' : ': $detail'})';
}

/// Credentials used to open a connection.
sealed class SshAuth {
  const SshAuth();
}

final class PasswordAuth extends SshAuth {
  const PasswordAuth(this.password);

  final String password;
}

final class KeyAuth extends SshAuth {
  const KeyAuth(this.privateKeyPem, {this.passphrase});

  final String privateKeyPem;
  final String? passphrase;
}

/// Output of a finished remote command.
class CommandResult {
  const CommandResult({required this.exitCode, required this.stdout, required this.stderr});

  final int exitCode;
  final String stdout;
  final String stderr;

  bool get ok => exitCode == 0;
}

/// A thin wrapper over [SSHClient] with error mapping and trust-on-first-use host keys.
class SshConnection {
  SshConnection._(this._client, this.hostKeyFingerprint);

  static const Duration _connectTimeout = Duration(seconds: 15);
  static const Duration _authTimeout = Duration(seconds: 20);

  final SSHClient _client;

  /// Hex fingerprint of the host key presented by the server.
  final String hostKeyFingerprint;

  /// Prefix that runs commands as root (`''` for root, `'sudo -n '` otherwise).
  String _sudo = '';

  /// Opens a connection to [host]:[port] as [username].
  ///
  /// When [expectedFingerprint] is set, a different host key aborts the
  /// connection with [SshFailure.hostKeyChanged].
  static Future<SshConnection> open({
    required String host,
    required int port,
    required String username,
    required SshAuth auth,
    String? expectedFingerprint,
  }) async {
    final List<SSHKeyPair>? identities;
    try {
      identities = switch (auth) {
        KeyAuth(:final privateKeyPem, :final passphrase) => SSHKeyPair.fromPem(privateKeyPem, passphrase),
        PasswordAuth() => null,
      };
    } on Object catch (e) {
      throw SshException(SshFailure.keyInvalid, '$e');
    }

    final SSHSocket socket;
    try {
      socket = await SSHSocket.connect(host, port, timeout: _connectTimeout);
    } on TimeoutException {
      throw const SshException(SshFailure.timeout);
    } on SocketException catch (e) {
      throw SshException(SshFailure.unreachable, e.message);
    }

    String? seenFingerprint;
    var hostKeyMismatch = false;
    final password = auth is PasswordAuth ? auth.password : null;
    final client = SSHClient(
      socket,
      username: username,
      identities: identities,
      onPasswordRequest: password == null ? null : () => password,
      onUserInfoRequest: password == null ? null : (request) => [for (final _ in request.prompts) password],
      onVerifyHostKey: (type, fingerprint) {
        seenFingerprint = _hex(fingerprint);
        hostKeyMismatch = expectedFingerprint != null && expectedFingerprint != seenFingerprint;
        return !hostKeyMismatch;
      },
      authTimeout: _authTimeout,
    );

    try {
      await client.authenticated;
    } on Object catch (e) {
      unawaited(client.close());
      if (hostKeyMismatch) throw const SshException(SshFailure.hostKeyChanged);
      if (e is SSHAuthAbortError) {
        final timedOut = e.message.toLowerCase().contains('timed out');
        throw SshException(timedOut ? SshFailure.timeout : SshFailure.connectionLost, '$e');
      }
      if (e is SSHAuthError) throw SshException(SshFailure.authFailed, '$e');
      if (e is TimeoutException) throw const SshException(SshFailure.timeout);
      throw SshException(SshFailure.unreachable, '$e');
    }
    return SshConnection._(client, seenFingerprint ?? '');
  }

  /// Verifies root access and remembers how to run commands as root.
  Future<void> ensureRoot() async {
    final id = await run('id -u');
    if (id.stdout.trim() == '0') {
      _sudo = '';
      return;
    }
    final sudo = await run('sudo -n true');
    if (!sudo.ok) throw const SshException(SshFailure.needsRoot);
    _sudo = 'sudo -n ';
  }

  /// [command] prefixed so that it runs as root.
  String asRoot(String command) => '$_sudo$command';

  /// Runs [command] and collects its output. [stdin] is written before EOF.
  Future<CommandResult> run(String command, {String? stdin}) async {
    final SSHSession session;
    try {
      session = await _client.execute(command);
    } on Object catch (e) {
      throw SshException(SshFailure.connectionLost, '$e');
    }
    final out = BytesBuilder(copy: false);
    final err = BytesBuilder(copy: false);
    final outDone = session.stdout.listen(out.add).asFuture<void>();
    final errDone = session.stderr.listen(err.add).asFuture<void>();
    if (stdin != null) session.stdin.add(utf8.encode(stdin));
    await session.stdin.close();
    await Future.wait([outDone, errDone, session.done]);
    return CommandResult(
      exitCode: session.exitCode ?? -1,
      stdout: utf8.decode(out.takeBytes(), allowMalformed: true),
      stderr: utf8.decode(err.takeBytes(), allowMalformed: true),
    );
  }

  /// Writes [content] to [path] on the server with mode 600.
  Future<void> upload(String path, String content) async {
    final result = await run('umask 077 && cat > ${shellQuote(path)}', stdin: content);
    if (!result.ok) throw SshException(SshFailure.connectionLost, result.stderr);
  }

  /// Streams stdout of [command] line by line until the command exits.
  Stream<String> lines(String command) async* {
    final SSHSession session;
    try {
      session = await _client.execute(command);
    } on Object catch (e) {
      throw SshException(SshFailure.connectionLost, '$e');
    }
    await session.stdin.close();
    yield* session.stdout.cast<List<int>>().transform(utf8.decoder).transform(const LineSplitter());
  }

  void close() => _client.close();

  static String _hex(Uint8List bytes) => bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
}
