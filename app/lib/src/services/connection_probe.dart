import 'dart:async';
import 'dart:convert';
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
  /// SSH answered with a banner; the problem, if any, is later.
  sshReady,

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

  /// The connection opens but SSH never says hello: sshd is hung or the server is overloaded.
  noBanner,

  /// Something other than SSH answers on the port.
  notSsh,
}

/// Network checks that run before the SSH handshake, so failures can be explained precisely.
abstract final class ConnectionProbe {
  static const Duration _resolveTimeout = Duration(seconds: 8);
  static const Duration _tcpTimeout = Duration(seconds: 10);
  static const Duration _bannerTimeout = Duration(seconds: 12);
  static const Duration _sideTimeout = Duration(seconds: 5);

  /// Ports tried to tell a filtered SSH port from a server that is down.
  static const List<int> _sidePorts = [443, 80];

  /// Resolves [host], connects to [port] and waits for the SSH banner.
  static Future<(ProbeVerdict, List<StageResult>)> run(
    String host,
    int port, {
    void Function(ConnectStage stage)? onStage,
  }) async {
    final results = <StageResult>[];
    final clock = Stopwatch()..start();

    onStage?.call(ConnectStage.resolve);
    final InternetAddress address;
    try {
      final parsed = InternetAddress.tryParse(host);
      address = parsed ?? (await InternetAddress.lookup(host).timeout(_resolveTimeout)).first;
      results.add(StageResult(ConnectStage.resolve, ok: true, elapsed: clock.elapsed, detail: address.address));
    } on Object catch (e) {
      results.add(StageResult(ConnectStage.resolve, ok: false, elapsed: clock.elapsed, detail: '$e'));
      return (await _hasNetwork() ? ProbeVerdict.hostNotFound : ProbeVerdict.noNetwork, results);
    }

    onStage?.call(ConnectStage.tcp);
    clock.reset();
    final Socket socket;
    try {
      socket = await Socket.connect(address, port, timeout: _tcpTimeout);
      results.add(StageResult(ConnectStage.tcp, ok: true, elapsed: clock.elapsed));
    } on SocketException catch (e) {
      results.add(StageResult(ConnectStage.tcp, ok: false, elapsed: clock.elapsed, detail: _socketError(e)));
      return (await _classifyTcpFailure(e, address), results);
    }

    onStage?.call(ConnectStage.banner);
    clock.reset();
    try {
      final banner = await _readBanner(socket).timeout(_bannerTimeout);
      final isSsh = banner.startsWith('SSH-');
      results.add(StageResult(ConnectStage.banner, ok: isSsh, elapsed: clock.elapsed, detail: banner));
      return (isSsh ? ProbeVerdict.sshReady : ProbeVerdict.notSsh, results);
    } on Object catch (e) {
      results.add(StageResult(ConnectStage.banner, ok: false, elapsed: clock.elapsed, detail: '$e'));
      return (ProbeVerdict.noBanner, results);
    } finally {
      socket.destroy();
    }
  }

  static Future<String> _readBanner(Socket socket) async {
    final buffer = StringBuffer();
    await for (final chunk in socket.cast<List<int>>().transform(const Utf8Decoder(allowMalformed: true))) {
      buffer.write(chunk);
      final text = buffer.toString();
      final end = text.indexOf('\n');
      if (end >= 0) return text.substring(0, end).trim();
      if (text.length > 512) return text.substring(0, 64);
    }
    throw const SocketException('Connection closed before the SSH banner');
  }

  static Future<ProbeVerdict> _classifyTcpFailure(SocketException error, InternetAddress address) async {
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

  static String _socketError(SocketException e) {
    final os = e.osError;
    return os == null ? e.message : '${os.message} (errno ${os.errorCode})';
  }
}
