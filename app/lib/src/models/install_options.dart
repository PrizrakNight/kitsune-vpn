import '../util/shell.dart';

/// Options passed to `kitsune-setup.sh` through `params.env`.
class InstallOptions {
  const InstallOptions({
    this.domain = '',
    this.email = '',
    this.realitySni = 'auto',
    this.clients = const ['phone', 'pc'],
    this.hysteria = true,
    this.hysteriaObfs = false,
    this.firewall = true,
    this.adblock = true,
    this.disablePassword = true,
    this.testSites = const [],
  });

  factory InstallOptions.fromJson(Map<String, Object?> json) => InstallOptions(
    domain: json['domain'] as String? ?? '',
    email: json['email'] as String? ?? '',
    realitySni: json['realitySni'] as String? ?? 'auto',
    clients: (json['clients'] as List<Object?>? ?? const ['phone', 'pc']).cast<String>(),
    hysteria: json['hysteria'] as bool? ?? true,
    hysteriaObfs: json['hysteriaObfs'] as bool? ?? false,
    firewall: json['firewall'] as bool? ?? true,
    adblock: json['adblock'] as bool? ?? true,
    disablePassword: json['disablePassword'] as bool? ?? true,
    testSites: (json['testSites'] as List<Object?>? ?? const []).cast<String>(),
  );

  static final RegExp profileNamePattern = RegExp(r'^[A-Za-z0-9_-]{1,32}$');
  static final RegExp hostPattern = RegExp(r'^([a-z0-9-]{1,63}\.)+[a-z0-9-]{2,63}$');

  final String domain;
  final String email;
  final String realitySni;
  final List<String> clients;
  final bool hysteria;
  final bool hysteriaObfs;
  final bool firewall;
  final bool adblock;
  final bool disablePassword;
  final List<String> testSites;

  InstallOptions copyWith({
    String? domain,
    String? email,
    String? realitySni,
    List<String>? clients,
    bool? hysteria,
    bool? hysteriaObfs,
    bool? firewall,
    bool? adblock,
    bool? disablePassword,
    List<String>? testSites,
  }) => InstallOptions(
    domain: domain ?? this.domain,
    email: email ?? this.email,
    realitySni: realitySni ?? this.realitySni,
    clients: clients ?? this.clients,
    hysteria: hysteria ?? this.hysteria,
    hysteriaObfs: hysteriaObfs ?? this.hysteriaObfs,
    firewall: firewall ?? this.firewall,
    adblock: adblock ?? this.adblock,
    disablePassword: disablePassword ?? this.disablePassword,
    testSites: testSites ?? this.testSites,
  );

  Map<String, Object?> toJson() => {
    'domain': domain,
    'email': email,
    'realitySni': realitySni,
    'clients': clients,
    'hysteria': hysteria,
    'hysteriaObfs': hysteriaObfs,
    'firewall': firewall,
    'adblock': adblock,
    'disablePassword': disablePassword,
    'testSites': testSites,
  };

  /// Renders the `params.env` file consumed by `kitsune-setup.sh`.
  String toParamsEnv({
    required int sshPort,
    bool regenerate = false,
    Set<String> skipSteps = const {},
  }) {
    final values = <String, String>{
      'DOMAIN': domain,
      'EMAIL': email,
      'REALITY_SNI': realitySni.isEmpty ? 'auto' : realitySni,
      'CLIENTS': clients.join(','),
      'SSH_PORT': '$sshPort',
      'ENABLE_HY': _flag(hysteria),
      'HY_OBFS': _flag(hysteriaObfs),
      'ENABLE_FW': _flag(firewall),
      'ADBLOCK': _flag(adblock),
      'DISABLE_PASSWORD': _flag(disablePassword),
      'TEST_SITES': testSites.join(','),
      'REGENERATE': _flag(regenerate),
      'SKIP': skipSteps.join(' '),
      'EVENTS': '1',
    };
    return values.entries.map((e) => '${e.key}=${shellQuote(e.value)}').join('\n');
  }

  static String _flag(bool value) => value ? '1' : '0';
}
