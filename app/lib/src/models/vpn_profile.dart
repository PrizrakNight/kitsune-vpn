/// A VPN endpoint in the format of the core (see `core/profile/profile.go`) with what the app knows about it.
class VpnProfile {
  const VpnProfile({
    required this.id,
    required this.fields,
    this.serverId,
    this.subscriptionId,
    this.inSwap = false,
    this.viaId,
    this.latency,
  });

  factory VpnProfile.fromJson(Map<String, Object?> json) => VpnProfile(
    id: json['id']! as String,
    fields: json['fields']! as Map<String, Object?>,
    serverId: json['serverId'] as String?,
    subscriptionId: json['subscriptionId'] as String?,
    inSwap: json['inSwap'] as bool? ?? false,
    viaId: json['viaId'] as String?,
    latency: json['latency'] as int?,
  );

  final String id;

  /// Connection parameters; empty ones are absent.
  final Map<String, Object?> fields;

  /// Own server the profile belongs to; such profiles follow the server and cannot be edited.
  final String? serverId;
  final String? subscriptionId;

  /// Whether Swap may move the session to this profile.
  final bool inSwap;

  /// Profile this one connects through.
  final String? viaId;

  /// Last measured latency in milliseconds, -1 if the server did not respond, `null` if not measured.
  final int? latency;

  String get name => text('name').isEmpty ? address : text('name');
  String get protocol => text('protocol');
  String get address => text('address');
  int get port => fields['port'] as int? ?? 0;

  /// A complete Xray config, which cannot be combined with other profiles.
  bool get isCustom => protocol == 'custom';

  /// A profile that disables certificate checks without a pin, which Xray does not allow.
  bool get needsPin => fields['insecure'] == true && text('certPin').isEmpty;

  String text(String key) => fields[key] as String? ?? '';

  /// Protocol, transport and security, such as "VLESS · XHTTP · REALITY".
  String get summary {
    if (isCustom) return 'Xray JSON';
    final transport = text('transport');
    return [
      protocolLabel(protocol),
      if (transport.isNotEmpty && transport != 'masque') transport.toUpperCase(),
      if (text('security').isNotEmpty && protocol != 'hysteria2') text('security').toUpperCase(),
    ].join(' · ');
  }

  /// Identifies profiles that connect to the same place in the same way.
  String get fingerprint {
    final entries = fields.entries.where((e) => e.key != 'name').map((e) => '${e.key}=${e.value}').toList()..sort();
    return entries.join('&');
  }

  VpnProfile copyWith({
    Map<String, Object?>? fields,
    bool? inSwap,
    String? Function()? viaId,
    int? Function()? latency,
  }) => VpnProfile(
    id: id,
    fields: fields ?? this.fields,
    serverId: serverId,
    subscriptionId: subscriptionId,
    inSwap: inSwap ?? this.inSwap,
    viaId: viaId == null ? this.viaId : viaId(),
    latency: latency == null ? this.latency : latency(),
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'fields': fields,
    'serverId': serverId,
    'subscriptionId': subscriptionId,
    'inSwap': inSwap,
    'viaId': viaId,
    'latency': latency,
  };
}

/// Usual spelling of a protocol name.
String protocolLabel(String protocol) => switch (protocol) {
  'vless' => 'VLESS',
  'vmess' => 'VMess',
  'trojan' => 'Trojan',
  'shadowsocks' => 'Shadowsocks',
  'hysteria2' => 'Hysteria2',
  'wireguard' => 'WireGuard',
  'socks' => 'SOCKS',
  'http' => 'HTTP',
  'masque' => 'MASQUE',
  _ => protocol,
};

/// A link that returns a list of profiles.
class Subscription {
  const Subscription({
    required this.id,
    required this.url,
    required this.name,
    this.updated,
    this.intervalHours = 24,
    this.used = 0,
    this.total = 0,
    this.expires,
  });

  factory Subscription.fromJson(Map<String, Object?> json) => Subscription(
    id: json['id']! as String,
    url: json['url']! as String,
    name: json['name']! as String,
    updated: _time(json['updated']),
    intervalHours: json['intervalHours'] as int? ?? 24,
    used: json['used'] as int? ?? 0,
    total: json['total'] as int? ?? 0,
    expires: _time(json['expires']),
  );

  final String id;
  final String url;
  final String name;
  final DateTime? updated;

  /// How often the list is refreshed; 0 means only by hand.
  final int intervalHours;

  /// Traffic used and allowed in bytes, as reported by the provider; 0 means unknown.
  final int used;
  final int total;
  final DateTime? expires;

  bool isStale(DateTime now) =>
      intervalHours > 0 && (updated == null || now.difference(updated!).inHours >= intervalHours);

  Subscription copyWith({
    String? url,
    String? name,
    DateTime? updated,
    int? intervalHours,
    int? used,
    int? total,
    DateTime? Function()? expires,
  }) => Subscription(
    id: id,
    url: url ?? this.url,
    name: name ?? this.name,
    updated: updated ?? this.updated,
    intervalHours: intervalHours ?? this.intervalHours,
    used: used ?? this.used,
    total: total ?? this.total,
    expires: expires == null ? this.expires : expires(),
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'url': url,
    'name': name,
    'updated': updated?.millisecondsSinceEpoch,
    'intervalHours': intervalHours,
    'used': used,
    'total': total,
    'expires': expires?.millisecondsSinceEpoch,
  };

  static DateTime? _time(Object? value) => value is int ? DateTime.fromMillisecondsSinceEpoch(value) : null;
}
