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

  /// Uploads the scripts and starts a new installation in the background.
  Future<void> start(
    SshConnection connection, {
    required InstallOptions options,
    required int sshPort,
    bool regenerate = false,
    Set<String> skipSteps = const {},
  }) async {
    await connection.ensureRoot();
    const dir = RemoteScripts.workDir;
    await RemoteScripts.upload(connection, [RemoteScripts.setup, RemoteScripts.clients]);
    await connection.upload(
      '$dir/$_params',
      options.toParamsEnv(sshPort: sshPort, regenerate: regenerate, skipSteps: skipSteps),
    );
    const launch =
        ': > $_events; setsid nohup bash ${RemoteScripts.setup} $_params > $_events 2>&1 < /dev/null & echo \$! > $_pid';
    final result = await connection.run('cd $dir && ${connection.asRoot('sh -c ${shellQuote(launch)}')}');
    if (!result.ok) throw SshException(SshFailure.connectionLost, result.stderr);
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
