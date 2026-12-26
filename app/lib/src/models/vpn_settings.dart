/// What goes through the VPN.
enum RoutingMode {
  /// Local sites go directly, everything else through the VPN.
  smart,
  all,

  /// Only the selected apps use the VPN.
  apps,
}

/// Where a [RoutingRule] sends the traffic.
enum RuleTarget { proxy, direct, block }

/// A user rule for some sites, addresses or ports. The first matching rule wins.
class RoutingRule {
  const RoutingRule({
    required this.name,
    this.enabled = true,
    this.target = RuleTarget.direct,
    this.domains = const [],
    this.ips = const [],
    this.port = '',
    this.network = '',
    this.protocols = const [],
  });

  factory RoutingRule.fromJson(Map<String, Object?> json) => RoutingRule(
    name: json['name'] as String? ?? '',
    enabled: json['enabled'] as bool? ?? true,
    target: RuleTarget.values.asNameMap()[json['outbound']] ?? RuleTarget.proxy,
    domains: _strings(json['domains']),
    ips: _strings(json['ips']),
    port: json['port'] as String? ?? '',
    network: json['network'] as String? ?? '',
    protocols: _strings(json['protocol']),
  );

  final String name;
  final bool enabled;
  final RuleTarget target;
  final List<String> domains;
  final List<String> ips;
  final String port;
  final String network;
  final List<String> protocols;

  RoutingRule withEnabled(bool enabled) => RoutingRule(
    name: name,
    enabled: enabled,
    target: target,
    domains: domains,
    ips: ips,
    port: port,
    network: network,
    protocols: protocols,
  );

  Map<String, Object?> toJson() => {
    'name': name,
    'enabled': enabled,
    'outbound': target.name,
    'domains': domains,
    'ips': ips,
    'port': port,
    'network': network,
    'protocol': protocols,
  };
}

/// Settings of the VPN client.
class VpnSettings {
  const VpnSettings({
    this.mode = RoutingMode.smart,
    this.bypassApps = const {},
    this.selectedApps = const {},
    this.rules = const [],
    this.swap = true,
    this.killSwitch = true,
    this.ipv6 = false,
    this.blockAds = true,
    this.startOnBoot = false,
    this.showSpeed = true,
    this.sniffing = true,
    this.fakeDns = false,
    this.remoteDns = defaultRemoteDns,
    this.directDns = defaultDirectDns,
    this.hosts = const {},
    this.mtu = 1500,
    this.fragment = false,
    this.fragmentPackets = 'tlshello',
    this.fragmentLength = '50-100',
    this.fragmentInterval = '10-20',
    this.localProxy = false,
    this.localPort = 10808,
    this.localLan = false,
    this.localUser = 'kitsune',
    this.localPassword = '',
    this.proxyOnly = false,
    this.verboseLog = false,
    this.probeUrl = '',
  });

  factory VpnSettings.fromJson(Map<String, Object?> json) {
    const d = VpnSettings();
    return VpnSettings(
      mode: RoutingMode.values.asNameMap()[json['mode']] ?? d.mode,
      bypassApps: _strings(json['bypassApps']).toSet(),
      selectedApps: _strings(json['selectedApps']).toSet(),
      rules: (json['rules'] as List<Object?>? ?? const [])
          .whereType<Map<String, Object?>>()
          .map(RoutingRule.fromJson)
          .toList(),
      swap: json['swap'] as bool? ?? d.swap,
      killSwitch: json['killSwitch'] as bool? ?? d.killSwitch,
      ipv6: json['ipv6'] as bool? ?? d.ipv6,
      blockAds: json['blockAds'] as bool? ?? d.blockAds,
      startOnBoot: json['startOnBoot'] as bool? ?? d.startOnBoot,
      showSpeed: json['showSpeed'] as bool? ?? d.showSpeed,
      sniffing: json['sniffing'] as bool? ?? d.sniffing,
      fakeDns: json['fakeDns'] as bool? ?? d.fakeDns,
      remoteDns: json['remoteDns'] is List<Object?> ? _strings(json['remoteDns']) : d.remoteDns,
      directDns: json['directDns'] as String? ?? d.directDns,
      hosts: (json['hosts'] as Map<String, Object?>? ?? const {}).map((k, v) => MapEntry(k, '$v')),
      mtu: json['mtu'] as int? ?? d.mtu,
      fragment: json['fragment'] as bool? ?? d.fragment,
      fragmentPackets: json['fragmentPackets'] as String? ?? d.fragmentPackets,
      fragmentLength: json['fragmentLength'] as String? ?? d.fragmentLength,
      fragmentInterval: json['fragmentInterval'] as String? ?? d.fragmentInterval,
      localProxy: json['localProxy'] as bool? ?? d.localProxy,
      localPort: json['localPort'] as int? ?? d.localPort,
      localLan: json['localLan'] as bool? ?? d.localLan,
      localUser: json['localUser'] as String? ?? d.localUser,
      localPassword: json['localPassword'] as String? ?? d.localPassword,
      proxyOnly: json['proxyOnly'] as bool? ?? d.proxyOnly,
      verboseLog: json['verboseLog'] as bool? ?? d.verboseLog,
      probeUrl: json['probeUrl'] as String? ?? d.probeUrl,
    );
  }

  static const List<String> defaultRemoteDns = ['https://1.1.1.1/dns-query', 'https://8.8.8.8/dns-query'];
  static const String defaultDirectDns = '77.88.8.8';

  final RoutingMode mode;

  /// Packages that go past the VPN in the [RoutingMode.smart] and [RoutingMode.all] modes.
  final Set<String> bypassApps;

  /// Packages that use the VPN in the [RoutingMode.apps] mode.
  final Set<String> selectedApps;
  final List<RoutingRule> rules;
  final bool swap;
  final bool killSwitch;
  final bool ipv6;
  final bool blockAds;
  final bool startOnBoot;
  final bool showSpeed;
  final bool sniffing;
  final bool fakeDns;
  final List<String> remoteDns;
  final String directDns;
  final Map<String, String> hosts;
  final int mtu;
  final bool fragment;
  final String fragmentPackets;
  final String fragmentLength;
  final String fragmentInterval;
  final bool localProxy;
  final int localPort;
  final bool localLan;
  final String localUser;
  final String localPassword;

  /// Runs only the local proxy, without taking over the traffic of the phone.
  final bool proxyOnly;
  final bool verboseLog;

  /// Address used to check the connection; empty means the built-in ones.
  final String probeUrl;

  /// Returns a copy with the JSON fields in [changes] replaced.
  VpnSettings change(Map<String, Object?> changes) => VpnSettings.fromJson({...toJson(), ...changes});

  Map<String, Object?> toJson() => {
    'mode': mode.name,
    'bypassApps': bypassApps.toList(),
    'selectedApps': selectedApps.toList(),
    'rules': [for (final rule in rules) rule.toJson()],
    'swap': swap,
    'killSwitch': killSwitch,
    'ipv6': ipv6,
    'blockAds': blockAds,
    'startOnBoot': startOnBoot,
    'showSpeed': showSpeed,
    'sniffing': sniffing,
    'fakeDns': fakeDns,
    'remoteDns': remoteDns,
    'directDns': directDns,
    'hosts': hosts,
    'mtu': mtu,
    'fragment': fragment,
    'fragmentPackets': fragmentPackets,
    'fragmentLength': fragmentLength,
    'fragmentInterval': fragmentInterval,
    'localProxy': localProxy,
    'localPort': localPort,
    'localLan': localLan,
    'localUser': localUser,
    'localPassword': localPassword,
    'proxyOnly': proxyOnly,
    'verboseLog': verboseLog,
    'probeUrl': probeUrl,
  };

  /// Settings in the format of the core (`core/config`, `Settings`).
  Map<String, Object?> toCore() => {
    'mode': mode == RoutingMode.smart ? 'smart' : 'all',
    'tun': !proxyOnly,
    'mtu': mtu,
    'ipv6': ipv6,
    'blockAds': blockAds,
    'sniffing': sniffing,
    'fakeDns': fakeDns,
    'remoteDns': remoteDns,
    'directDns': directDns,
    'hosts': hosts,
    'rules': [for (final rule in rules) rule.toJson()],
    'fragment': {
      'enabled': fragment,
      'packets': fragmentPackets,
      'length': fragmentLength,
      'interval': fragmentInterval,
    },
    'local': {
      'enabled': localProxy || proxyOnly,
      'port': localPort,
      'lan': localLan,
      'username': localUser,
      'password': localPassword,
    },
    'logLevel': verboseLog ? 'info' : 'warning',
  };
}

List<String> _strings(Object? value) => value is List<Object?> ? value.whereType<String>().toList() : const [];
