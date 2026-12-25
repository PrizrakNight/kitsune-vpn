import '../models/install_event.dart';
import '../models/install_options.dart';
import '../util/shell.dart';
import 'remote_scripts.dart';
import 'ssh_client.dart';

/// Runs `kitsune-setup.sh` detached on the server and follows its events.
///
/// The installer survives a dropped connection: [follow] can re-attach at any
/// time and replays the event log from the beginning.
class Installer {
  const Installer();

  static const String _events = 'events.log';
  static const String _pid = 'setup.pid';
  static const String _params = 'params.env';

  /// Uploads the scripts and starts an installation in the background.
  ///
  /// With [resume], steps finished by the previous failed run are not repeated.
  Future<void> start(
    SshConnection connection, {
    required InstallOptions options,
    required int sshPort,
    bool regenerate = false,
    bool resume = false,
    Set<String> skipSteps = const {},
  }) async {
    await connection.ensureRoot();
    await stop(connection);
    const dir = RemoteScripts.workDir;
    await RemoteScripts.upload(connection, [RemoteScripts.setup, RemoteScripts.clients]);
    await connection.upload(
      '$dir/$_params',
      options.toParamsEnv(sshPort: sshPort, regenerate: regenerate, resume: resume, skipSteps: skipSteps),
    );
    const launch =
        ': > $_events; setsid nohup bash ${RemoteScripts.setup} $_params > $_events 2>&1 < /dev/null & echo \$! > $_pid';
    final result = await connection.run('cd $dir && ${connection.asRoot('sh -c ${shellQuote(launch)}')}');
    if (!result.ok) throw SshException(SshFailure.connectionLost, result.stderr);
  }

  /// Stops an installer that is still running, together with the commands it started.
  Future<void> stop(SshConnection connection) async {
    const script =
        'P=\$(cat $_pid 2>/dev/null); [ -n "\$P" ] && [ -d "/proc/\$P" ] || exit 0; '
        'kill -TERM -- -\$P 2>/dev/null || kill -TERM \$P 2>/dev/null; '
        'for i in 1 2 3 4 5 6 7 8 9 10; do [ -d "/proc/\$P" ] || exit 0; sleep 0.5; done; '
        'kill -KILL -- -\$P 2>/dev/null || kill -KILL \$P 2>/dev/null; exit 0';
    await connection.run(
      'cd ${RemoteScripts.workDir} 2>/dev/null && ${connection.asRoot('sh -c ${shellQuote(script)}')}',
    );
  }

  /// Whether an installation process is still running on the server.
  Future<bool> isRunning(SshConnection connection) async {
    final result = await connection.run(
      'P=\$(cat ${RemoteScripts.workDir}/$_pid 2>/dev/null) && [ -n "\$P" ] && [ -d "/proc/\$P" ]',
    );
    return result.ok;
  }

  /// Streams installation events until the installer finishes or fails.
  ///
  /// Throws [SshException] when the connection drops while the installer keeps running, and
  /// yields [InstallInterrupted] when the installer stopped without finishing.
  Stream<InstallEvent> follow(SshConnection connection) async* {
    const command =
        'cd ${RemoteScripts.workDir} && (tail -n +1 -F $_events 2>/dev/null & T=\$!; '
        'P=\$(cat $_pid 2>/dev/null); '
        'while [ -n "\$P" ] && [ -d "/proc/\$P" ]; do sleep 1; done; '
        'sleep 1; kill \$T 2>/dev/null)';
    await for (final line in connection.lines(command)) {
      final event = InstallEvent.parse(line);
      if (event == null) continue;
      yield event;
      if (event is InstallFinished || event is StepFailed) return;
    }
    if (await isRunning(connection)) throw const SshException(SshFailure.connectionLost);
    yield const InstallInterrupted();
  }
}
