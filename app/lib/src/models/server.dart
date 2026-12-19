import 'install_options.dart';
import 'server_message.dart';

/// Lifecycle of a server inside the app.
enum ServerStatus { added, installing, ready, failed }

/// A VPS managed by the app, including the SSH identity used to reach it.
class Server {
  const Server({
    required this.id,
    required this.host,
    required this.port,
    required this.username,
    required this.privateKeyPem,
    required this.publicKeyBody,
    this.keyPassphrase,
    this.hostKeyFingerprint,
    this.name,
    this.status = ServerStatus.added,
    this.options = const InstallOptions(),
    this.summary,
    this.securityScore,
  });

  factory Server.fromJson(Map<String, Object?> json) => Server(
    id: json['id']! as String,
    host: json['host']! as String,
    port: json['port']! as int,
    username: json['username']! as String,
    privateKeyPem: json['privateKeyPem']! as String,
    publicKeyBody: json['publicKeyBody'] as String? ?? '',
    keyPassphrase: json['keyPassphrase'] as String?,
    hostKeyFingerprint: json['hostKeyFingerprint'] as String?,
    name: json['name'] as String?,
    status: ServerStatus.values.asNameMap()[json['status']] ?? ServerStatus.added,
    options: json['options'] is Map<String, Object?>
        ? InstallOptions.fromJson(json['options']! as Map<String, Object?>)
        : const InstallOptions(),
    summary: json['summary'] is Map<String, Object?>
        ? ServerSummary.fromJson(json['summary']! as Map<String, Object?>)
        : null,
    securityScore: json['securityScore'] as int?,
  );

  final String id;
  final String host;
  final int port;
  final String username;

  /// Private key in PEM form, kept only in encrypted storage.
  final String privateKeyPem;

  /// Base64 body of the public key, passed to the security script as trusted.
  final String publicKeyBody;
  final String? keyPassphrase;

  /// Host key fingerprint recorded on first contact (trust on first use).
  final String? hostKeyFingerprint;
  final String? name;
  final ServerStatus status;
  final InstallOptions options;
  final ServerSummary? summary;
  final int? securityScore;

  String get displayName => name?.isNotEmpty == true ? name! : host;

  Server copyWith({
    String? hostKeyFingerprint,
    String? name,
    ServerStatus? status,
    InstallOptions? options,
    ServerSummary? summary,
    int? securityScore,
  }) => Server(
    id: id,
    host: host,
    port: port,
    username: username,
    privateKeyPem: privateKeyPem,
    publicKeyBody: publicKeyBody,
    keyPassphrase: keyPassphrase,
    hostKeyFingerprint: hostKeyFingerprint ?? this.hostKeyFingerprint,
    name: name ?? this.name,
    status: status ?? this.status,
    options: options ?? this.options,
    summary: summary ?? this.summary,
    securityScore: securityScore ?? this.securityScore,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'host': host,
    'port': port,
    'username': username,
    'privateKeyPem': privateKeyPem,
    'publicKeyBody': publicKeyBody,
    'keyPassphrase': keyPassphrase,
    'hostKeyFingerprint': hostKeyFingerprint,
    'name': name,
    'status': status.name,
    'options': options.toJson(),
    'summary': summary?.toJson(),
    'securityScore': securityScore,
  };
}

/// Result of a completed installation (`out/summary.json`).
class ServerSummary {
  const ServerSummary({
    required this.serverIp,
    required this.domain,
    required this.realitySni,
    required this.adblock,
    required this.hysteria,
    required this.clients,
    required this.verify,
  });

  /// Builds a summary from `kitsune-clients.sh list`, keeping [verify] from the last install.
  factory ServerSummary.fromListing(Map<String, Object?> json, {List<ServerMessage> verify = const []}) {
    final server = json['server'] as Map<String, Object?>? ?? const {};
    return ServerSummary.fromJson({...server, 'clients': json['clients']}).copyWith(verify: verify);
  }

  factory ServerSummary.fromJson(Map<String, Object?> json) => ServerSummary(
    serverIp: json['server_ip'] as String? ?? '',
    domain: json['domain'] as String? ?? '',
    realitySni: json['reality_sni'] as String? ?? '',
    adblock: json['adblock'] as bool? ?? false,
    hysteria: json['hysteria'] as bool? ?? false,
    clients: (json['clients'] as List<Object?>? ?? const [])
        .whereType<Map<String, Object?>>()
        .map(ClientProfile.fromJson)
        .toList(),
    verify: (json['verify'] as List<Object?>? ?? const [])
        .whereType<Map<String, Object?>>()
        .map(ServerMessage.fromJson)
        .toList(),
  );

  final String serverIp;
  final String domain;
  final String realitySni;
  final bool adblock;
  final bool hysteria;
  final List<ClientProfile> clients;
  final List<ServerMessage> verify;

  /// Clients that currently have access.
  List<ClientProfile> get activeClients => clients.where((c) => c.active).toList();

  ServerSummary copyWith({List<ClientProfile>? clients, List<ServerMessage>? verify}) => ServerSummary(
    serverIp: serverIp,
    domain: domain,
    realitySni: realitySni,
    adblock: adblock,
    hysteria: hysteria,
    clients: clients ?? this.clients,
    verify: verify ?? this.verify,
  );

  Map<String, Object?> toJson() => {
    'server_ip': serverIp,
    'domain': domain,
    'reality_sni': realitySni,
    'adblock': adblock,
    'hysteria': hysteria,
    'clients': clients.map((c) => c.toJson()).toList(),
    'verify': verify.map((m) => m.toJson()).toList(),
  };
}

/// One client (access key) on a server, with its configs.
class ClientProfile {
  const ClientProfile({
    required this.id,
    required this.name,
    required this.created,
    required this.expires,
    required this.active,
    required this.vlessLink,
    required this.hysteriaLink,
    required this.subscriptionUrl,
    required this.smartConfig,
    required this.fullConfig,
  });

  factory ClientProfile.fromJson(Map<String, Object?> json) => ClientProfile(
    id: json['id'] as String? ?? json['name'] as String? ?? '',
    name: json['name'] as String? ?? '',
    created: _time(json['created']),
    expires: _time(json['expires']),
    active: json['active'] as bool? ?? true,
    vlessLink: json['vless'] as String? ?? '',
    hysteriaLink: json['hysteria2'] as String? ?? '',
    subscriptionUrl: json['subscription_url'] as String? ?? '',
    smartConfig: json['smart_json'] as Map<String, Object?>? ?? const {},
    fullConfig: json['full_json'] as Map<String, Object?>? ?? const {},
  );

  final String id;
  final String name;
  final DateTime? created;

  /// When access ends; `null` means never.
  final DateTime? expires;

  /// Whether the client still has access, as reported by the server.
  final bool active;
  final String vlessLink;
  final String hysteriaLink;
  final String subscriptionUrl;
  final Map<String, Object?> smartConfig;
  final Map<String, Object?> fullConfig;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'created': _seconds(created),
    'expires': _seconds(expires),
    'active': active,
    'vless': vlessLink,
    'hysteria2': hysteriaLink,
    'subscription_url': subscriptionUrl,
    'smart_json': smartConfig,
    'full_json': fullConfig,
  };

  static DateTime? _time(Object? seconds) =>
      seconds is int && seconds > 0 ? DateTime.fromMillisecondsSinceEpoch(seconds * 1000) : null;

  static int _seconds(DateTime? time) => time == null ? 0 : time.millisecondsSinceEpoch ~/ 1000;
}
