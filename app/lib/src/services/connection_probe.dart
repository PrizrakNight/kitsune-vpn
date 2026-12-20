import 'dart:async';
import 'dart:io';

/// Stages of opening an SSH connection, in order.
enum ConnectStage { resolve, tcp, banner, handshake, auth, ready }

/// Outcome of one [ConnectStage].
class StageResult {
  const StageResult(this.stage, {required this.ok, required this.elapsed, this.detail = ''});

  final ConnectStage stage;
  final bool ok;
  final Duration elapsed;

  /// Technical detail such as the SSH banner or the socket error.
  final String detail;
}

/// What the network-level checks found out about a server.
enum ProbeVerdict {
  /// The phone has no network connection.
  noNetwork,

  /// The host name does not resolve.
  hostNotFound,

  /// The server actively refused the SSH port: it is up, but nothing listens there.
  refused,

  /// No answer on the SSH port while other ports of the server answer: the port is filtered,
  /// for example by a firewall or a fail2ban ban of this phone's address.
  sshBlocked,

  /// No answer on any port: the server is off, frozen or the address is wrong.
  noResponse,

}

/// Network checks used to explain why a connection could not be opened.
///
/// They add no extra connection to the SSH port: an aborted connection counts against the
/// client in OpenSSH's per-source penalties.
abstract final class ConnectionProbe {
  static const Duration _resolveTimeout = Duration(seconds: 8);
  static const Duration _sideTimeout = Duration(seconds: 5);

  /// Ports tried to tell a filtered SSH port from a server that is down.
  static const List<int> _sidePorts = [443, 80];

  /// Resolves [host]; on failure returns the verdict that explains it.
  static Future<(InternetAddress?, ProbeVerdict?, String)> resolve(String host) async {
    final parsed = InternetAddress.tryParse(host.trim());
    if (parsed != null) return (parsed, null, parsed.address);
    try {
      final address = (await InternetAddress.lookup(host.trim()).timeout(_resolveTimeout)).first;
      return (address, null, address.address);
    } on Object catch (e) {
      return (null, await _hasNetwork() ? ProbeVerdict.hostNotFound : ProbeVerdict.noNetwork, '$e');
    }
  }

  /// Explains a failed TCP connection to the SSH port of [address].
  static Future<ProbeVerdict> classifyTcpFailure(SocketException error, InternetAddress address) async {
    if (_isRefused(error)) return ProbeVerdict.refused;
    if (_isNetworkDown(error) && !await _hasNetwork()) return ProbeVerdict.noNetwork;
    for (final side in _sidePorts) {
      if (await _answers(address, side)) return ProbeVerdict.sshBlocked;
    }
    return await _hasNetwork() ? ProbeVerdict.noResponse : ProbeVerdict.noNetwork;
  }

  /// Whether [port] answers at all; a refusal counts, because it proves the host is up.
  static Future<bool> _answers(InternetAddress address, int port) async {
    try {
      final socket = await Socket.connect(address, port, timeout: _sideTimeout);
      socket.destroy();
      return true;
    } on SocketException catch (e) {
      return _isRefused(e);
    }
  }

  static Future<bool> _hasNetwork() async {
    try {
      final socket = await Socket.connect('1.1.1.1', 443, timeout: _sideTimeout);
      socket.destroy();
      return true;
    } on SocketException {
      return false;
    }
  }

  static bool _isRefused(SocketException e) =>
      const {111, 61, 10061}.contains(e.osError?.errorCode) || e.message.toLowerCase().contains('refused');

  static bool _isNetworkDown(SocketException e) => const {101, 51, 10051}.contains(e.osError?.errorCode);

  /// Readable text for a socket error.
  static String describe(SocketException e) {
    final os = e.osError;
    return os == null ? e.message : '${os.message} (errno ${os.errorCode})';
  }
}
