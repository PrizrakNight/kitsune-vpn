import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kitsune/src/models/install_event.dart';
import 'package:kitsune/src/models/install_options.dart';
import 'package:kitsune/src/models/server.dart';
import 'package:kitsune/src/services/client_manager.dart';
import 'package:kitsune/src/services/installer.dart';
import 'package:kitsune/src/services/security_auditor.dart';
import 'package:kitsune/src/services/server_access.dart';
import 'package:kitsune/src/services/ssh_client.dart';

/// Installs Kitsune on a fresh Debian server described by `KITSUNE_E2E`
/// (`host:port:password`) the same way the app does; skipped when the variable is not set.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final target = Platform.environment['KITSUNE_E2E']?.split(':');
  final skip = target == null || target.length != 3 ? 'KITSUNE_E2E is not set' : null;
  final host = target?[0] ?? '';
  final port = int.tryParse(target?[1] ?? '') ?? 22;
  final password = target?[2] ?? '';
  const access = ServerAccess();
  const installer = Installer();
  const clients = ClientManager();
  const timeout = Timeout(Duration(minutes: 30));

  late Server server;

  test('signs in with a password and installs a key', () async {
    server = await access.addWithPassword(host: host, port: port, username: 'root', password: password);
  }, skip: skip);

  test(
    'first install finishes',
    () async {
      final steps = await _install(access, installer, server);
      final ids = steps.map((s) => s.id).toList();
      expect(ids, containsAll(['step_firewall', 'step_hardening', 'step_links', 'step_verify']));
    },
    skip: skip,
    timeout: timeout,
  );

  test('SSH still accepts the key, and only the key', () async {
    final connection = await access.connect(server);
    final version = await connection.run('/usr/local/bin/xray version | head -n1');
    stdout.writeln('installed: ${version.stdout.trim()}');
    connection.close();
    await expectLater(
      access.addWithPassword(host: host, port: port, username: 'root', password: password),
      throwsA(isA<SshException>().having((e) => e.failure, 'failure', SshFailure.passwordRejected)),
    );
  }, skip: skip);

  test('configs can be listed, added and revoked', () async {
    final summary = await clients.list(server);
    expect(summary.activeClients.map((c) => c.name), contains('main'));

    final added = await clients.add(server, 'e2e phone', expires: DateTime.now().add(const Duration(days: 1)));
    final addedAt = DateTime.now();
    expect(added.vlessLink, startsWith('vless://'));
    await _expectRestartedAfter(access, server, addedAt);

    await clients.revoke(server, added.id);
    final revokedAt = DateTime.now();
    await _expectRestartedAfter(access, server, revokedAt);
    final after = await clients.list(server);
    expect(after.activeClients.map((c) => c.id), isNot(contains(added.id)));
  }, skip: skip);

  test(
    'a second install over a working server finishes',
    () async {
      await _install(access, installer, server);
      final summary = await clients.list(server);
      expect(summary.activeClients.map((c) => c.name), contains('main'));
    },
    skip: skip,
    timeout: timeout,
  );

  test(
    'retrying a failed step does not repeat the finished ones',
    () async {
      const serverEnv = '/etc/kitsune/server.env';
      const countRuns = 'grep -c "^==== " /var/log/kitsune-setup.log';
      Future<String> onServer(String command) async {
        final connection = await access.connect(server);
        try {
          return (await connection.run(command)).stdout.trim();
        } finally {
          connection.close();
        }
      }

      await onServer('chattr +i $serverEnv');
      final before = await _install(access, installer, server, failsAt: 'step_links');
      await onServer('chattr -i $serverEnv');
      final runsBefore = int.parse(await onServer(countRuns));

      final after = await _install(access, installer, server, resume: true);
      final runsAfter = int.parse(await onServer(countRuns));
      expect(after.take(before.length).map((s) => s.id), before.map((s) => s.id));
      expect(runsAfter - runsBefore, 2, reason: 'only step_links and step_verify should run');
    },
    skip: skip,
    timeout: timeout,
  );

  test('security audit runs on the installed server', () async {
    final report = await const SecurityAuditor().audit(server);
    stdout.writeln('security score: ${report.score}');
    for (final check in report.checks) {
      stdout.writeln('  ${check.id}: ${check.isIssue ? 'issue (${check.severity.name})' : 'ok'}');
    }
    expect(report.score, greaterThan(0));
  }, skip: skip);
}

/// Checks that Xray picked up a client change by restarting after the answer was received,
/// so that a phone connected through this VPN gets the answer first, and that it runs again.
Future<void> _expectRestartedAfter(ServerAccess access, Server server, DateTime answeredAt) async {
  final connection = await access.connect(server);
  try {
    var state = '';
    for (var attempt = 0; attempt < 30; attempt++) {
      await Future<void>.delayed(const Duration(seconds: 2));
      final result = await connection.run(
        r'echo "$(systemctl is-active xray) $(date -d "$(systemctl show -p ActiveEnterTimestamp --value xray)" +%s)"',
      );
      state = result.stdout.trim();
      final [active, since] = state.split(' ');
      final startedAt = DateTime.fromMillisecondsSinceEpoch((int.tryParse(since) ?? 0) * 1000);
      if (active == 'active' && startedAt.isAfter(answeredAt)) return;
    }
    fail('Xray did not restart after the answer: $state');
  } finally {
    connection.close();
  }
}

/// The longest time a step may go without any new event before the test calls it stuck.
const Duration _stuckAfter = Duration(minutes: 4);

/// Runs the installer like the app does: reconnects when the connection drops and fails
/// when a step reports an error or stops making progress.
///
/// With [failsAt], the install has to fail at that step, and the steps finished before it are
/// returned.
Future<List<StepFinished>> _install(
  ServerAccess access,
  Installer installer,
  Server server, {
  bool resume = false,
  String? failsAt,
}) async {
  final clock = Stopwatch()..start();
  final finished = <StepFinished>[];
  var started = false;
  var reconnects = 0;
  String current = '-';

  void log(String text) => stdout.writeln('[${_clock(clock.elapsed)}] $text');

  while (true) {
    SshConnection? connection;
    try {
      connection = await access.connect(server);
      if (!started) {
        await installer.start(connection, options: const InstallOptions(), sshPort: server.port, resume: resume);
        started = true;
        log('installer started');
      }
      final events = installer
          .follow(connection)
          .timeout(
            _stuckAfter,
            onTimeout: (sink) => sink.addError(TimeoutException('step "$current" made no progress for $_stuckAfter')),
          );
      await for (final event in events) {
        switch (event) {
          case StepStarted(:final index, :final total, :final id):
            current = id;
            log('step $index/$total $id started');
          case StepFinished():
            finished.add(event);
            log('step ${event.id} finished in ${event.seconds} s');
          case StepSkipped(:final id):
            log('step $id skipped');
          case StepFailed() when event.id == failsAt:
            log('step ${event.id} failed as expected');
            return finished;
          case StepFailed():
            fail('step ${event.id} failed (exit ${event.exitCode}): ${event.error?.text}\n${event.log.join('\n')}');
          case InstallFinished():
            log('install finished; reconnects: $reconnects');
            return finished;
          case InstallInterrupted():
            fail('installer stopped without finishing during step "$current"');
          case StepActivity(:final text):
            log('  $text');
          case InstallResult():
            break;
        }
      }
    } on SshException catch (e) {
      if (!e.isTransient || reconnects >= 20) rethrow;
      reconnects++;
      log('connection lost during step "$current" (${e.failure.name}: ${e.detail}); reconnecting');
      await Future<void>.delayed(const Duration(seconds: 5));
    } finally {
      connection?.close();
    }
  }
}

String _clock(Duration d) =>
    '${d.inMinutes.toString().padLeft(2, '0')}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
