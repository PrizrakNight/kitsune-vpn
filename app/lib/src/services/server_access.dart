import 'dart:math';

import '../models/server.dart';
import '../util/shell.dart';
import 'key_generator.dart';
import 'remote_scripts.dart';
import 'ssh_client.dart';

/// Progress of adding a server.
enum AccessStage { connecting, installingKey, verifyingKey }

/// Opens connections to known servers and registers new ones.
class ServerAccess {
  const ServerAccess();

  /// Connects to [server] with its stored key and verifies its host key.
  Future<SshConnection> connect(Server server, {void Function(ConnectStage stage)? onStage}) => SshConnection.open(
    host: server.host,
    port: server.port,
    username: server.username,
    auth: KeyAuth(server.privateKeyPem, passphrase: server.keyPassphrase),
    expectedFingerprint: server.hostKeyFingerprint,
    onStage: onStage,
  );

  /// Signs in with a password once, installs a new device key and verifies it.
  Future<Server> addWithPassword({
    required String host,
    required int port,
    required String username,
    required String password,
    void Function(AccessStage stage)? onStage,
  }) async {
    onStage?.call(AccessStage.connecting);
    final key = generateEd25519Key();
    final bootstrap = await SshConnection.open(
      host: host,
      port: port,
      username: username,
      auth: PasswordAuth(password),
    );
    final String fingerprint;
    try {
      onStage?.call(AccessStage.installingKey);
      final script = await RemoteScripts.load(RemoteScripts.authorizeKey);
      final result = await bootstrap.run('sh -s -- ${shellQuote(key.authorizedKeysLine)}', stdin: script);
      if (!result.ok) throw SshException(SshFailure.keyRejected, result.stderr);
      fingerprint = bootstrap.hostKeyFingerprint;
    } finally {
      bootstrap.close();
    }

    onStage?.call(AccessStage.verifyingKey);
    final draft = Server(
      id: _newId(),
      host: host,
      port: port,
      username: username,
      privateKeyPem: key.privateKeyPem,
      publicKeyBody: key.publicKeyBody,
      hostKeyFingerprint: fingerprint,
    );
    try {
      return await _finish(draft);
    } on SshException catch (e) {
      if (e.failure == SshFailure.authFailed) throw const SshException(SshFailure.keyRejected);
      rethrow;
    }
  }

  /// Lets another device sign in to [server] with the public key in [authorizedKeysLine].
  Future<void> authorizeDevice(Server server, String authorizedKeysLine) async {
    final line = authorizedKeysLine.trim();
    if (!isPublicKeyLine(line)) throw const SshException(SshFailure.keyInvalid);
    final connection = await connect(server);
    try {
      final script = await RemoteScripts.load(RemoteScripts.authorizeKey);
      final result = await connection.run('sh -s -- ${shellQuote(line)}', stdin: script);
      if (!result.ok) throw SshException(SshFailure.keyRejected, result.stderr);
    } finally {
      connection.close();
    }
  }

  /// Whether [line] looks like an `authorized_keys` entry for an Ed25519 key.
  static bool isPublicKeyLine(String line) =>
      RegExp(r'^ssh-ed25519 AAAAC3NzaC1lZDI1NTE5[A-Za-z0-9+/]{40,}={0,2}( [^\n\r]{0,80})?$').hasMatch(line.trim());

  /// Registers a server reachable with an existing private key.
  Future<Server> addWithKey({
    required String host,
    required int port,
    required String username,
    required String privateKeyPem,
    String? passphrase,
    void Function(AccessStage stage)? onStage,
  }) async {
    onStage?.call(AccessStage.connecting);
    final body = publicKeyBodyOf(privateKeyPem, passphrase: passphrase);
    if (body.isEmpty) throw const SshException(SshFailure.keyInvalid);
    return _finish(
      Server(
        id: _newId(),
        host: host,
        port: port,
        username: username,
        privateKeyPem: privateKeyPem,
        publicKeyBody: body,
        keyPassphrase: passphrase?.isEmpty == true ? null : passphrase,
      ),
    );
  }

  Future<Server> _finish(Server draft) async {
    final connection = await connect(draft);
    try {
      await connection.ensureRoot();
      final hostname = (await connection.run('hostname')).stdout.trim();
      return draft.copyWith(
        hostKeyFingerprint: connection.hostKeyFingerprint,
        name: hostname.isEmpty ? null : hostname,
      );
    } finally {
      connection.close();
    }
  }

  static String _newId() {
    final random = Random.secure();
    return List.generate(16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }
}
