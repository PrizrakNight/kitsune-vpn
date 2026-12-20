import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kitsune/src/services/client_manager.dart';
import 'package:kitsune/src/services/key_generator.dart';
import 'package:kitsune/src/services/security_auditor.dart';
import 'package:kitsune/src/services/server_access.dart';
import 'package:kitsune/src/services/ssh_client.dart';

/// Runs against a disposable SSH server described by `KITSUNE_TEST_SSH`
/// (`host:port:password`); skipped when the variable is not set.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final target = Platform.environment['KITSUNE_TEST_SSH']?.split(':');
  final skip = target == null || target.length != 3 ? 'KITSUNE_TEST_SSH is not set' : null;
  final host = target?[0] ?? '';
  final port = int.tryParse(target?[1] ?? '') ?? 22;
  final password = target?[2] ?? '';
  const access = ServerAccess();

  for (final user in ['root', 'deploy']) {
    test('password sign-in installs a working key for $user', () async {
      final stages = <AccessStage>[];
      final server = await access.addWithPassword(
        host: host,
        port: port,
        username: user,
        password: password,
        onStage: stages.add,
      );
      expect(stages, AccessStage.values);
      expect(server.hostKeyFingerprint, isNotEmpty);
      expect(server.publicKeyBody, startsWith('AAAAC3NzaC1lZDI1NTE5'));

      final connection = await access.connect(server);
      try {
        await connection.ensureRoot();
        final whoami = await connection.run(connection.asRoot('id -u'));
        expect(whoami.stdout.trim(), '0');

        await connection.run('mkdir -p kitsune-test');
        await connection.upload('kitsune-test/hello.txt', "it's a test\n");
        final echo = await connection.run('cat kitsune-test/hello.txt');
        expect(echo.stdout, "it's a test\n");

        final piped = await connection.run('wc -c', stdin: 'abc');
        expect(piped.stdout.trim(), '3');
      } finally {
        connection.close();
      }

      final again = await access.addWithKey(
        host: host,
        port: port,
        username: user,
        privateKeyPem: server.privateKeyPem,
      );
      expect(again.publicKeyBody, server.publicKeyBody);
    }, skip: skip);
  }

  test('a wrong password is reported as a rejected password', () async {
    await expectLater(
      access.addWithPassword(host: host, port: port, username: 'root', password: 'wrong-password'),
      throwsA(isA<SshException>().having((e) => e.failure, 'failure', SshFailure.passwordRejected)),
    );
  }, skip: skip);

  test('a closed port is reported as refused, with diagnostics', () async {
    await expectLater(
      access.addWithPassword(host: host, port: 1, username: 'root', password: password),
      throwsA(
        isA<SshException>().having((e) => e.failure, 'failure', SshFailure.refused).having(
          (e) => e.stages.map((s) => s.stage),
          'stages',
          [ConnectStage.resolve, ConnectStage.tcp],
        ),
      ),
    );
  }, skip: skip);

  test('a fresh server is not mistaken for a set-up one', () async {
    final server = await access.addWithPassword(host: host, port: port, username: 'root', password: password);
    final adopted = await const ClientManager().adoptIfSetUp(server);
    expect(adopted.status, server.status);
    expect(adopted.summary, isNull);
  }, skip: skip);

  test('another phone gets access through an access code', () async {
    final first = await access.addWithPassword(host: host, port: port, username: 'deploy', password: password);
    final second = generateEd25519Key();
    await access.authorizeDevice(first, second.authorizedKeysLine);
    final paired = await access.addWithKey(
      host: host,
      port: port,
      username: 'deploy',
      privateKeyPem: second.privateKeyPem,
    );
    expect(paired.publicKeyBody, second.publicKeyBody);
    await expectLater(
      access.authorizeDevice(first, 'ssh-rsa AAAA not-a-kitsune-code'),
      throwsA(isA<SshException>().having((e) => e.failure, 'failure', SshFailure.keyInvalid)),
    );
  }, skip: skip);

  test('aborted connections do not lock the phone out of SSH', () async {
    final server = await access.addWithPassword(host: host, port: port, username: 'root', password: password);
    for (var i = 0; i < 20; i++) {
      final socket = await Socket.connect(host, port);
      socket.destroy();
    }
    // sshd's MaxStartups drops new connections while many unauthenticated ones are pending.
    await Future<void>.delayed(const Duration(seconds: 3));
    final connection = await access.connect(server);
    connection.close();
  }, skip: skip);

  test('security audit returns a score', () async {
    final server = await access.addWithPassword(host: host, port: port, username: 'root', password: password);
    final report = await const SecurityAuditor().audit(server);
    expect(report.score, inInclusiveRange(0, 100));
    expect(report.checks, isNotEmpty);
    expect(report.issues.map((c) => c.id), contains('ssh_password'));
  }, skip: skip);
}
