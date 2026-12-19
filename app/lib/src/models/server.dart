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

/// Client configs generated for one access profile.
class ClientProfile {
  const ClientProfile({
    required this.name,
    required this.vlessLink,
    required this.hysteriaLink,
    required this.subscriptionUrl,
    required this.smartConfig,
    required this.fullConfig,
  });

  factory ClientProfile.fromJson(Map<String, Object?> json) => ClientProfile(
    name: json['name'] as String? ?? '',
    vlessLink: json['vless'] as String? ?? '',
    hysteriaLink: json['hysteria2'] as String? ?? '',
    subscriptionUrl: json['subscription_url'] as String? ?? '',
    smartConfig: json['smart_json'] as Map<String, Object?>? ?? const {},
    fullConfig: json['full_json'] as Map<String, Object?>? ?? const {},
  );

  final String name;
  final String vlessLink;
  final String hysteriaLink;
  final String subscriptionUrl;
  final Map<String, Object?> smartConfig;
  final Map<String, Object?> fullConfig;

  Map<String, Object?> toJson() => {
    'name': name,
    'vless': vlessLink,
    'hysteria2': hysteriaLink,
    'subscription_url': subscriptionUrl,
    'smart_json': smartConfig,
    'full_json': fullConfig,
  };
}
