import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';

import '../util/shell.dart';
import 'connection_probe.dart';

export 'connection_probe.dart' show ConnectStage, StageResult;

/// Why an SSH operation failed.
enum SshFailure {
  /// The phone has no network connection.
  noNetwork,

  /// The host name does not resolve.
  hostNotFound,

  /// No answer from the server at all.
  unreachable,

  /// The server is up but refuses connections on the SSH port.
  refused,

  /// The server is up but the SSH port does not answer (firewall or ban).
  sshBlocked,

  /// The port answers, but SSH stays silent: sshd or the whole server is hung or overloaded.
  noBanner,

  /// The port answers, but SSH closes the connection without a greeting, as OpenSSH does for
  /// an address it penalises after aborted or failed sign-ins.
  sshRefused,

  /// SSH greeted the client but did not finish the key exchange or sign-in in time.
  timeout,

  /// The server rejected the password.
  passwordRejected,

  /// The server rejected the key.
  authFailed,
  keyInvalid,
  hostKeyChanged,
  needsRoot,

  /// A key installed with a password was not accepted afterwards.
  keyRejected,

  /// The connection dropped after it was established.
  connectionLost,

  /// A remote command produced no result in time.
  commandTimeout,
}

/// An SSH error with a machine-readable [failure] kind and the checks that led to it.
class SshException implements Exception {
  const SshException(this.failure, [this.detail = '', this.stages = const []]);

  final SshFailure failure;
  final String detail;

  /// Connection stages that were checked, for diagnostics.
  final List<StageResult> stages;

  /// Whether retrying later may succeed without the user changing anything.
  bool get isTransient => const {
    SshFailure.noNetwork,
    SshFailure.unreachable,
    SshFailure.sshBlocked,
    SshFailure.noBanner,
    SshFailure.sshRefused,
    SshFailure.timeout,
    SshFailure.connectionLost,
    SshFailure.commandTimeout,
  }.contains(failure);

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
  SshConnection._(this._client, this.hostKeyFingerprint, this.stages);

  static const Duration _connectTimeout = Duration(seconds: 15);
  static const Duration _authTimeout = Duration(seconds: 25);

  /// Upper bound for the key exchange and sign-in together.
  static const Duration _handshakeTimeout = Duration(seconds: 40);

  /// Default limit for a command that should finish quickly.
  static const Duration commandTimeout = Duration(seconds: 90);

  final SSHClient _client;

  /// Hex fingerprint of the host key presented by the server.
  final String hostKeyFingerprint;

  /// How the connection was established, for diagnostics.
  final List<StageResult> stages;

  /// Prefix that runs commands as root (`''` for root, `'sudo -n '` otherwise).
  String _sudo = '';

  /// Opens a connection to [host]:[port] as [username].
  ///
  /// When [expectedFingerprint] is set, a different host key aborts the
  /// connection with [SshFailure.hostKeyChanged]. [onStage] reports progress, so a slow
  /// step is visible rather than silent.
  static Future<SshConnection> open({
    required String host,
    required int port,
    required String username,
    required SshAuth auth,
    String? expectedFingerprint,
    void Function(ConnectStage stage)? onStage,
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

    final stages = <StageResult>[];
    final clock = Stopwatch()..start();

    onStage?.call(ConnectStage.resolve);
    final (address, resolveFailure, resolved) = await ConnectionProbe.resolve(host);
    stages.add(StageResult(ConnectStage.resolve, ok: address != null, elapsed: clock.elapsed, detail: resolved));
    if (address == null) {
      throw SshException(
        resolveFailure == ProbeVerdict.noNetwork ? SshFailure.noNetwork : SshFailure.hostNotFound,
        resolved,
        stages,
      );
    }

    onStage?.call(ConnectStage.tcp);
    clock.reset();
    final Socket raw;
    try {
      raw = await Socket.connect(address, port, timeout: _connectTimeout);
    } on SocketException catch (e) {
      final detail = ConnectionProbe.describe(e);
      stages.add(StageResult(ConnectStage.tcp, ok: false, elapsed: clock.elapsed, detail: detail));
      final failure = switch (await ConnectionProbe.classifyTcpFailure(e, address)) {
        ProbeVerdict.noNetwork => SshFailure.noNetwork,
        ProbeVerdict.hostNotFound => SshFailure.hostNotFound,
        ProbeVerdict.refused => SshFailure.refused,
        ProbeVerdict.sshBlocked => SshFailure.sshBlocked,
        ProbeVerdict.noResponse => SshFailure.unreachable,
      };
      throw SshException(failure, detail, stages);
    }
    stages.add(StageResult(ConnectStage.tcp, ok: true, elapsed: clock.elapsed));

    onStage?.call(ConnectStage.banner);
    clock.reset();
    var greeted = false;
    final socket = _ObservedSocket(raw, () {
      greeted = true;
      stages.add(StageResult(ConnectStage.banner, ok: true, elapsed: clock.elapsed));
      clock.reset();
      onStage?.call(ConnectStage.handshake);
    });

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
        onStage?.call(ConnectStage.auth);
        stages.add(StageResult(ConnectStage.handshake, ok: true, elapsed: clock.elapsed));
        clock.reset();
        seenFingerprint = _hex(fingerprint);
        hostKeyMismatch = expectedFingerprint != null && expectedFingerprint != seenFingerprint;
        return !hostKeyMismatch;
      },
      authTimeout: _authTimeout,
    );

    try {
      await client.authenticated.timeout(_handshakeTimeout);
    } on Object catch (e) {
      unawaited(client.close());
      final stage = !greeted
          ? ConnectStage.banner
          : seenFingerprint == null
          ? ConnectStage.handshake
          : ConnectStage.auth;
      stages.add(StageResult(stage, ok: false, elapsed: clock.elapsed, detail: '$e'));
      final failure = switch (e) {
        _ when hostKeyMismatch => SshFailure.hostKeyChanged,
        TimeoutException() when !greeted => SshFailure.noBanner,
        _ when !greeted => SshFailure.sshRefused,
        SSHAuthAbortError(:final message) when message.toLowerCase().contains('timed out') => SshFailure.timeout,
        SSHAuthAbortError() => SshFailure.connectionLost,
        SSHAuthError() => auth is PasswordAuth ? SshFailure.passwordRejected : SshFailure.authFailed,
        TimeoutException() => SshFailure.timeout,
        _ => SshFailure.connectionLost,
      };
      throw SshException(failure, '$e', stages);
    }
    stages.add(StageResult(ConnectStage.auth, ok: true, elapsed: clock.elapsed));
    onStage?.call(ConnectStage.ready);
    return SshConnection._(client, seenFingerprint ?? '', stages);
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
  ///
  /// Fails with [SshFailure.commandTimeout] when the command does not finish within [timeout].
  Future<CommandResult> run(String command, {String? stdin, Duration timeout = commandTimeout}) async {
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
    try {
      await Future.wait([outDone, errDone, session.done]).timeout(timeout);
    } on TimeoutException {
      session.close();
      throw SshException(SshFailure.commandTimeout, command.split(' ').take(3).join(' '));
    } on SSHError catch (e) {
      throw SshException(SshFailure.connectionLost, '$e');
    }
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

/// A socket for [SSHClient] that reports when the server sends its first bytes (the SSH banner).
class _ObservedSocket implements SSHSocket {
  _ObservedSocket(this._socket, this._onFirstData);

  final Socket _socket;
  void Function()? _onFirstData;

  @override
  late final Stream<Uint8List> stream = _socket.map((chunk) {
    final callback = _onFirstData;
    _onFirstData = null;
    callback?.call();
    return chunk;
  });

  @override
  StreamSink<List<int>> get sink => _socket;

  @override
  Future<void> get done => _socket.done;

  @override
  Future<void> close() => _socket.close();

  @override
  void destroy() => _socket.destroy();

  @override
  Future<void> flush() => _socket.flush();
}
