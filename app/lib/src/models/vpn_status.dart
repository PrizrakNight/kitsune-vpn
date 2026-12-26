/// Phase of the VPN session as shown to the user.
enum VpnPhase {
  off,
  connecting,
  connected,
  reconnecting,

  /// The phone has no network.
  offline,

  /// The session could not start and the traffic is held back by the kill switch.
  failed,
}

/// A notable moment of a session; [kind] is defined by the core (`tunnel.Event`).
class VpnEvent {
  const VpnEvent({required this.time, required this.kind, required this.profileId});

  final DateTime time;
  final String kind;
  final String profileId;
}

/// State of the VPN service.
class VpnStatus {
  const VpnStatus({
    this.phase = VpnPhase.off,
    this.error,
    this.activeId = '',
    this.onReserve = false,
    this.since,
    this.down = 0,
    this.up = 0,
    this.downTotal = 0,
    this.upTotal = 0,
    this.ads = 0,
    this.address = '',
    this.country = '',
    this.latency = const {},
    this.events = const [],
  });

  factory VpnStatus.fromJson(Map<String, Object?> json) {
    final core = json['core'] as Map<String, Object?>? ?? const {};
    int number(String key) => (core[key] as num?)?.toInt() ?? 0;
    final since = number('since');
    return VpnStatus(
      phase: switch (json['state']) {
        'starting' => VpnPhase.connecting,
        'failed' => VpnPhase.failed,
        'running' => VpnPhase.values.asNameMap()[core['phase']] ?? VpnPhase.connecting,
        _ => VpnPhase.off,
      },
      error: json['error'] as String?,
      activeId: core['active'] as String? ?? '',
      onReserve: core['reserve'] as bool? ?? false,
      since: since == 0 ? null : DateTime.fromMillisecondsSinceEpoch(since),
      down: number('down'),
      up: number('up'),
      downTotal: number('downTotal'),
      upTotal: number('upTotal'),
      ads: number('ads'),
      address: core['address'] as String? ?? '',
      country: core['country'] as String? ?? '',
      latency: {
        for (final MapEntry(:key, :value) in (core['latency'] as Map<String, Object?>? ?? const {}).entries)
          key: (value! as num).toInt(),
      },
      events: [
        for (final event in (core['events'] as List<Object?>? ?? const []).whereType<Map<String, Object?>>())
          VpnEvent(
            time: DateTime.fromMillisecondsSinceEpoch(event['time']! as int),
            kind: event['kind']! as String,
            profileId: event['node']! as String,
          ),
      ],
    );
  }

  final VpnPhase phase;
  final String? error;
  final String activeId;

  /// Whether Swap has moved the session away from the primary profile.
  final bool onReserve;
  final DateTime? since;

  /// Speed in bytes per second.
  final int down;
  final int up;
  final int downTotal;
  final int upTotal;
  final int ads;

  /// Address and country that sites see.
  final String address;
  final String country;

  /// Latency in milliseconds by profile id.
  final Map<String, int> latency;
  final List<VpnEvent> events;

  bool get isOn => phase != VpnPhase.off;
  bool get isConnected => phase == VpnPhase.connected;
}
