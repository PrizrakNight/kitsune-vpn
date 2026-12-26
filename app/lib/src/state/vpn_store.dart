import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../models/server.dart';
import '../models/vpn_profile.dart';
import '../models/vpn_settings.dart';
import '../models/vpn_status.dart';
import '../services/subscription_client.dart';
import '../services/vpn_platform.dart';

/// One point of the speed graph, in bytes per second.
typedef SpeedSample = ({int down, int up});

/// Actions the app can be opened with; they match the constants of `MainActivity`.
const String openServersAction = 'io.github.prizraknight.kitsune.SERVERS';
const String connectAction = 'io.github.prizraknight.kitsune.CONNECT';

/// Profiles, settings and the state of the VPN client.
class VpnStore extends ChangeNotifier {
  VpnStore({this.platform = const VpnPlatform(), this._subscriptionClient = const SubscriptionClient()});

  static const int historyLength = 60;
  static const String _secretName = 'vpn';

  final VpnPlatform platform;
  final SubscriptionClient _subscriptionClient;

  /// Links and actions the app was opened with.
  final StreamController<String> _opened = StreamController();

  List<VpnProfile> _profiles = const [];
  List<Subscription> _subscriptions = const [];
  VpnSettings _settings = const VpnSettings();
  String? _primaryId;
  VpnStatus _status = const VpnStatus();
  final List<SpeedSample> _history = [];
  final Set<String> _measuring = {};
  StreamSubscription<Object>? _events;
  Timer? _reconnect;
  Future<void> _saving = Future.value();
  bool _loaded = false;

  List<VpnProfile> get profiles => _profiles;
  List<Subscription> get subscriptions => _subscriptions;
  VpnSettings get settings => _settings;
  VpnStatus get status => _status;
  List<SpeedSample> get history => _history;
  Set<String> get measuring => _measuring;
  bool get isLoaded => _loaded;
  Stream<String> get opened => _opened.stream;

  /// Profile chosen by the user, the first one until a choice is made.
  VpnProfile? get primary => byId(_primaryId) ?? _profiles.firstOrNull;

  /// Profile in use, which differs from [primary] after a swap.
  VpnProfile? get active => byId(_status.activeId) ?? primary;

  VpnProfile? byId(String? id) {
    for (final profile in _profiles) {
      if (profile.id == id) return profile;
    }
    return null;
  }

  Future<void> load() async {
    _events ??= platform.events().listen(_onEvent, onError: (_) {});
    try {
      final raw = await platform.readSecret(_secretName);
      if (raw != null) _restore(jsonDecode(raw) as Map<String, Object?>);
    } on VpnException {
      // Without the platform, as in widget tests, the client starts empty.
    }
    _loaded = true;
    notifyListeners();
  }

  @override
  void dispose() {
    unawaited(_events?.cancel());
    unawaited(_opened.close());
    _reconnect?.cancel();
    super.dispose();
  }

  void _onEvent(Object event) {
    if (event is String) {
      _opened.add(event);
    } else if (event is VpnStatus) {
      _status = event;
      if (event.isOn) {
        _history.add((down: event.down, up: event.up));
        if (_history.length > historyLength) _history.removeAt(0);
      } else {
        _history.clear();
      }
      notifyListeners();
    }
  }

  // Connection

  /// Connects with [primary]. Returns `false` if the user did not allow a VPN.
  Future<bool> connect() async {
    if (primary == null) throw const VpnException('no_profiles');
    if (!_settings.proxyOnly && !await platform.prepare()) return false;
    await _start();
    return true;
  }

  /// Profile of the own server [serverId], preferring the one in use.
  VpnProfile? ofServer(String serverId) {
    final own = _profiles.where((p) => p.serverId == serverId);
    return own.where((p) => p.id == _status.activeId).firstOrNull ?? own.firstOrNull;
  }

  /// Shows the main screen connected to the profile [id].
  void openConnected(String id) {
    if (!_status.isOn || _status.activeId != id) setPrimary(id);
    _opened.add(connectAction);
  }

  Future<void> disconnect() {
    _reconnect?.cancel();
    return platform.stop();
  }

  Future<void> _start() async {
    _reconnect?.cancel();
    final session = buildSession();
    await platform.check(session['core']! as Map<String, Object?>);
    await platform.saveSession(session);
    await platform.start();
  }

  /// Describes the session for the service. The first node is the primary one.
  Map<String, Object?> buildSession() {
    final first = primary!;
    final pool = _settings.swap && !first.isCustom
        ? _profiles.where((p) => p.inSwap && p.id != first.id && !p.isCustom && !p.needsPin)
        : const <VpnProfile>[];
    final nodes = [first, ...pool];
    final onlySelected = _settings.mode == RoutingMode.apps;
    return {
      'core': {
        'nodes': [for (final profile in nodes) node(profile)],
        'settings': _settings.toCore(),
        'swap': nodes.length > 1,
        'probeUrls': _probeUrls,
      },
      'android': {
        'names': {for (final profile in nodes) profile.id: profile.name},
        'tun': !_settings.proxyOnly,
        'mtu': _settings.mtu,
        'ipv6': _settings.ipv6,
        'killSwitch': _settings.killSwitch,
        'startOnBoot': _settings.startOnBoot,
        'showSpeed': _settings.showSpeed,
        'onlySelected': onlySelected,
        'packages': (onlySelected ? _settings.selectedApps : _settings.bypassApps).toList(),
      },
    };
  }

  List<String> get _probeUrls => [if (_settings.probeUrl.isNotEmpty) _settings.probeUrl];

  /// A profile with the profiles it connects through, nearest to the phone first.
  Map<String, Object?> node(VpnProfile profile) {
    final via = <VpnProfile>[];
    final seen = {profile.id};
    for (var next = byId(profile.viaId); next != null && seen.add(next.id) && !next.isCustom; next = byId(next.viaId)) {
      via.insert(0, next);
    }
    return {
      'id': profile.id,
      'profile': profile.fields,
      'via': [for (final hop in via) hop.fields],
    };
  }

  /// Applies changed settings to a running session. Quick successive changes cause one reconnection.
  void _sessionChanged() {
    _reconnect?.cancel();
    _reconnect = Timer(const Duration(milliseconds: 700), () async {
      if (primary == null) return;
      try {
        if (_status.isOn) {
          await _start();
        } else {
          await platform.saveSession(buildSession());
        }
      } on VpnException catch (e) {
        _status = VpnStatus(phase: _status.phase, error: e.message, activeId: _status.activeId);
        notifyListeners();
      }
    });
  }

  // Profiles

  /// Makes [id] the primary profile and moves a running session to it.
  void setPrimary(String id) {
    if (_primaryId == id && _status.activeId == id) return;
    _primaryId = id;
    _changed(session: true);
  }

  void setInSwap(String id, bool inSwap) => _replace(byId(id)!.copyWith(inSwap: inSwap));

  void setVia(String id, String? viaId) => _replace(byId(id)!.copyWith(viaId: () => viaId));

  void updateFields(String id, Map<String, Object?> fields) =>
      _replace(byId(id)!.copyWith(fields: fields, latency: () => null));

  /// Reads links and configs from [text] and adds the new ones; returns their ids.
  Future<ImportResult> read(String text) => platform.import(text);

  List<String> add(List<Map<String, Object?>> list, {String? subscriptionId}) {
    final added = [for (final fields in list) VpnProfile(id: newId(), fields: fields, subscriptionId: subscriptionId)];
    _profiles = [..._profiles, ...added];
    _changed();
    return [for (final profile in added) profile.id];
  }

  void remove(Iterable<String> ids) {
    final removed = ids.toSet();
    final wasActive = removed.contains(primary?.id) || removed.contains(_status.activeId);
    _profiles = [
      for (final profile in _profiles)
        if (!removed.contains(profile.id))
          removed.contains(profile.viaId) ? profile.copyWith(viaId: () => null) : profile,
    ];
    if (_profiles.isEmpty && _status.isOn) unawaited(disconnect());
    _changed(session: wasActive);
  }

  /// Removes profiles that repeat an earlier one; returns their number.
  int removeDuplicates() {
    final seen = <String>{};
    final repeated = [
      for (final profile in _profiles)
        if (!seen.add(profile.fingerprint) && profile.serverId == null) profile.id,
    ];
    if (repeated.isNotEmpty) remove(repeated);
    return repeated.length;
  }

  /// Removes profiles that did not respond to the last measurement; returns their number.
  int removeUnreachable() {
    final dead = [
      for (final profile in _profiles)
        if (profile.latency == -1 && profile.serverId == null) profile.id,
    ];
    if (dead.isNotEmpty) remove(dead);
    return dead.length;
  }

  void sortByLatency() {
    int rank(VpnProfile p) => switch (p.latency) {
      null => 1 << 30,
      -1 => 1 << 31,
      final value => value,
    };
    _profiles = [..._profiles]..sort((a, b) => rank(a).compareTo(rank(b)));
    _changed();
  }

  void move(int from, int to) {
    final list = [..._profiles];
    list.insert(to, list.removeAt(from));
    _profiles = list;
    _changed();
  }

  /// Measures the latency of [ids], or of every profile. Results appear as they arrive.
  Future<void> measure({Iterable<String>? ids, bool tcp = false}) async {
    final targets = [
      for (final profile in _profiles)
        if ((ids == null || ids.contains(profile.id)) && !_measuring.contains(profile.id)) profile,
    ];
    _measuring.addAll(targets.map((p) => p.id));
    notifyListeners();
    const batch = 8;
    try {
      for (var i = 0; i < targets.length; i += batch) {
        final part = targets.sublist(i, min(i + batch, targets.length));
        final latency = await platform.measure([for (final p in part) node(p)], tcp: tcp, urls: _probeUrls);
        _measuring.removeAll(latency.keys);
        _profiles = [
          for (final profile in _profiles)
            latency.containsKey(profile.id) ? profile.copyWith(latency: () => latency[profile.id]) : profile,
        ];
        notifyListeners();
      }
    } finally {
      _measuring.removeAll(targets.map((p) => p.id));
      _changed();
    }
  }

  /// Keeps the profiles of own servers in line with [servers].
  Future<void> syncServers(List<Server> servers) async {
    final wanted = <String, ({String serverId, String name, String link})>{};
    for (final server in servers) {
      final client = server.summary?.activeClients.firstOrNull;
      if (server.status != ServerStatus.ready || client == null) continue;
      final links = {'x': (client.vlessLink, 'XHTTP'), 'h': (client.hysteriaLink, 'Hysteria2')};
      for (final MapEntry(key: kind, value: (link, label)) in links.entries) {
        if (link.isEmpty) continue;
        wanted['${server.id}:$kind'] = (serverId: server.id, name: '${server.displayName} · $label', link: link);
      }
    }
    final own = <VpnProfile>[];
    for (final MapEntry(key: id, value: item) in wanted.entries) {
      final ImportResult result;
      try {
        result = await platform.import(item.link);
      } on VpnException {
        return;
      }
      if (result.profiles.isEmpty) continue;
      final known = byId(id);
      own.add(
        VpnProfile(
          id: id,
          fields: {...result.profiles.first, 'name': item.name},
          serverId: item.serverId,
          inSwap: known?.inSwap ?? true,
          viaId: known?.viaId,
          latency: known?.latency,
        ),
      );
    }
    String signature(Iterable<VpnProfile> list) =>
        [for (final p in list) '${p.id} ${p.name} ${p.fingerprint}'].join('\n');
    final current = _profiles.where((p) => p.serverId != null);
    if (signature(own) == signature(current)) return;
    final used = _status.isOn ? byId(_status.activeId)?.fingerprint : null;
    _profiles = [...own, ..._profiles.where((p) => p.serverId == null)];
    _changed(session: used != null && byId(_status.activeId)?.fingerprint != used);
  }

  // Subscriptions

  /// Adds a subscription and loads it; returns the number of profiles. Nothing is added on failure.
  Future<int> addSubscription(String url, {String? name}) async {
    final subscription = Subscription(id: newId(), url: url, name: name ?? Uri.parse(url).host);
    return _refresh(subscription, rename: name == null);
  }

  Future<int> refreshSubscription(String id) => _refresh(_subscriptions.firstWhere((s) => s.id == id));

  /// Refreshes the subscriptions whose update interval has passed.
  Future<void> refreshStale() async {
    final now = DateTime.now();
    for (final subscription in _subscriptions.where((s) => s.isStale(now)).toList()) {
      try {
        await _refresh(subscription);
      } on Exception {
        continue;
      }
    }
  }

  /// Replaces the profiles of a subscription, keeping the choices made for those that stay.
  Future<int> _refresh(Subscription subscription, {bool rename = false}) async {
    final data = await _subscriptionClient.fetch(subscription.url);
    final result = await platform.import(data.body);
    if (result.profiles.isEmpty) throw const FormatException('The subscription has no profiles');
    final known = {
      for (final profile in _profiles)
        if (profile.subscriptionId == subscription.id) profile.fingerprint: profile,
    };
    final fresh = <VpnProfile>[];
    for (final fields in result.profiles) {
      final profile = VpnProfile(id: newId(), fields: fields, subscriptionId: subscription.id);
      final same = known.remove(profile.fingerprint);
      fresh.add(same?.copyWith(fields: fields) ?? profile);
    }
    final lostActive = known.values.any((p) => p.id == _primaryId || p.id == _status.activeId);
    final updated = subscription.copyWith(
      name: rename ? data.title : null,
      updated: DateTime.now(),
      intervalHours: data.intervalHours,
      used: data.used,
      total: data.total,
      expires: () => data.expires,
    );
    _subscriptions = [..._subscriptions.where((s) => s.id != subscription.id), updated];
    _profiles = [..._profiles.where((p) => p.subscriptionId != subscription.id), ...fresh];
    _changed(session: lostActive);
    return fresh.length;
  }

  void updateSubscription(Subscription subscription) {
    _subscriptions = [for (final s in _subscriptions) s.id == subscription.id ? subscription : s];
    _changed();
  }

  void removeSubscription(String id) {
    _subscriptions = _subscriptions.where((s) => s.id != id).toList();
    remove([
      for (final profile in _profiles)
        if (profile.subscriptionId == id) profile.id,
    ]);
  }

  // Settings

  /// Replaces the settings named in [changes], see [VpnSettings.toJson].
  void change(Map<String, Object?> changes) {
    _settings = _settings.change(changes);
    if ((_settings.localLan || _settings.proxyOnly || _settings.localProxy) && _settings.localPassword.isEmpty) {
      _settings = _settings.change({'localPassword': newId()});
    }
    _changed(session: true);
  }

  // Storage

  /// Everything except the profiles of own servers, which come from the servers themselves.
  String exportBackup() => jsonEncode(_snapshot(_profiles.where((p) => p.serverId == null)));

  /// Replaces profiles and settings with those of a backup.
  void importBackup(String text) {
    final json = jsonDecode(text);
    if (json is! Map<String, Object?> || json['profiles'] is! List<Object?>) throw const FormatException();
    final own = _profiles.where((p) => p.serverId != null).toList();
    _restore(json);
    _profiles = [...own, ..._profiles.where((p) => p.serverId == null)];
    _changed(session: true);
  }

  Map<String, Object?> _snapshot(Iterable<VpnProfile> profiles) => {
    'version': 1,
    'profiles': [for (final profile in profiles) profile.toJson()],
    'subscriptions': [for (final subscription in _subscriptions) subscription.toJson()],
    'settings': _settings.toJson(),
    'primary': _primaryId,
  };

  void _restore(Map<String, Object?> json) {
    List<Map<String, Object?>> list(String key) => (json[key] as List<Object?>? ?? const []).cast();
    _profiles = list('profiles').map(VpnProfile.fromJson).toList();
    _subscriptions = list('subscriptions').map(Subscription.fromJson).toList();
    _settings = VpnSettings.fromJson(json['settings'] as Map<String, Object?>? ?? const {});
    _primaryId = json['primary'] as String?;
  }

  void _replace(VpnProfile profile) {
    _profiles = [for (final p in _profiles) p.id == profile.id ? profile : p];
    _changed(session: profile.inSwap || profile.id == primary?.id || profile.id == _status.activeId);
  }

  void _changed({bool session = false}) {
    notifyListeners();
    final data = jsonEncode(_snapshot(_profiles));
    _saving = _saving.then((_) => platform.writeSecret(_secretName, data)).catchError((_) {});
    if (session || !_status.isOn) _sessionChanged();
  }

  /// A random identifier, also used as a password of the local proxy.
  static String newId() {
    final random = Random.secure();
    return List.generate(16, (_) => random.nextInt(16).toRadixString(16)).join();
  }
}

/// Provides the [VpnStore] to the widget tree.
class VpnScope extends InheritedNotifier<VpnStore> {
  const VpnScope({super.key, required VpnStore store, required super.child}) : super(notifier: store);

  static VpnStore of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<VpnScope>()!.notifier!;

  /// Reads the store without subscribing to changes.
  static VpnStore read(BuildContext context) => context.getInheritedWidgetOfExactType<VpnScope>()!.notifier!;
}
