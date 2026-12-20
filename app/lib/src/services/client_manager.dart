import '../models/server.dart';
import '../models/server_message.dart';
import 'remote_scripts.dart';
import 'server_access.dart';
import 'ssh_client.dart';

/// Manages clients (access keys) on a server through `kitsune-clients.sh`.
class ClientManager {
  const ClientManager({this.access = const ServerAccess()});

  final ServerAccess access;

  /// Whether the server already runs a Kitsune setup that can be managed without installing.
  Future<bool> isSetUp(SshConnection connection) async {
    final json = await RemoteScripts.runJsonOk(connection, RemoteScripts.clients, ['probe']);
    return json['compatible'] == true;
  }

  /// Marks [server] as ready with its clients when it is already set up; returns it unchanged otherwise.
  Future<Server> adoptIfSetUp(Server server) => _withRoot(server, (c) async {
    if (!await isSetUp(c)) return server;
    return server.copyWith(status: ServerStatus.ready, summary: await listOn(c));
  });

  /// Current server info and clients, keeping the last install's checks.
  Future<ServerSummary> list(Server server) => _withRoot(server, (c) => listOn(c, verify: server.summary?.verify));

  /// [list] over an already open connection.
  Future<ServerSummary> listOn(SshConnection connection, {List<ServerMessage>? verify}) async {
    final json = await RemoteScripts.runJsonOk(connection, RemoteScripts.clients, ['list']);
    return ServerSummary.fromListing(json, verify: verify ?? const []);
  }

  /// Creates a client called [name] that stops working at [expires], or never when `null`.
  ///
  /// When the connection drops before the answer arrives, the server may still have created
  /// the client: it is looked up by name over a new connection before the error is reported.
  Future<ClientProfile> add(Server server, String name, {DateTime? expires}) async {
    final seconds = expires == null ? 0 : expires.millisecondsSinceEpoch ~/ 1000;
    final startedAt = DateTime.now().subtract(const Duration(minutes: 1));
    try {
      return await _withRoot(server, (c) async {
        final json = await RemoteScripts.runJsonOk(c, RemoteScripts.clients, ['add', name, '$seconds']);
        return ClientProfile.fromJson(json['client'] as Map<String, Object?>? ?? const {});
      });
    } on SshException catch (e) {
      if (!e.isTransient) rethrow;
      final ServerSummary summary;
      try {
        summary = await list(server);
      } on Object {
        throw e;
      }
      for (final client in summary.activeClients) {
        final created = client.created;
        if (client.name == name && (created == null || created.isAfter(startedAt))) return client;
      }
      rethrow;
    }
  }

  /// Deletes the client [id] and cuts its access.
  Future<void> revoke(Server server, String id) =>
      _withRoot(server, (c) => RemoteScripts.runJsonOk(c, RemoteScripts.clients, ['revoke', id]));

  Future<T> _withRoot<T>(Server server, Future<T> Function(SshConnection) action) async {
    final connection = await access.connect(server);
    try {
      await connection.ensureRoot();
      return await action(connection);
    } finally {
      connection.close();
    }
  }
}
