import 'dart:async';
import 'dart:typed_data';

import 'package:kitsune/src/models/vpn_status.dart';
import 'package:kitsune/src/services/vpn_platform.dart';

/// VPN service that lives in memory. Links are understood as `name=address:port` or by their address.
class FakeVpnPlatform extends VpnPlatform {
  FakeVpnPlatform({this.usageData = const {}, this.appList = const []});

  final Map<String, Object?> usageData;
  final List<InstalledApp> appList;
  final StreamController<Object> controller = StreamController.broadcast(sync: true);
  final Map<String, String> secrets = {};
  final List<Map<String, Object?>> sessions = [];
  final Map<String, int> latency = {};
  bool allowed = true;
  int starts = 0;
  int stops = 0;
  VpnException? checkError;

  @override
  Stream<Object> events() => controller.stream;

  @override
  Future<ImportResult> import(String text) async {
    final profiles = <Map<String, Object?>>[];
    var skipped = 0;
    for (final line in text.split('\n').where((line) => line.isNotEmpty)) {
      final match = RegExp(r'^(.+)=(.+):(\d+)$').firstMatch(line);
      final link = Uri.tryParse(line);
      if (link != null && link.isScheme('vless') || link != null && link.isScheme('hysteria2')) {
        profiles.add(vpnFields(Uri.decodeComponent(link.fragment), address: link.host, port: link.port));
      } else if (match == null) {
        skipped++;
      } else {
        profiles.add(vpnFields(match[1]!, address: match[2]!, port: int.parse(match[3]!)));
      }
    }
    return ImportResult(profiles, skipped);
  }

  @override
  Future<String> link(Map<String, Object?> profile) async => 'vless://${profile['address']}';

  @override
  Future<void> check(Map<String, Object?> session) async {
    if (checkError case final error?) throw error;
  }

  @override
  Future<String> config(Map<String, Object?> session) async => '{}';

  @override
  Future<Map<String, int>> measure(
    List<Map<String, Object?>> nodes, {
    bool tcp = false,
    List<String> urls = const [],
  }) async => {for (final node in nodes) node['id']! as String: latency[node['id']] ?? -1};

  @override
  Future<String> coreVersion() async => '26.12.22';

  @override
  Future<String?> readSecret(String name) async => secrets[name];

  @override
  Future<void> writeSecret(String name, String text) async => secrets[name] = text;

  @override
  Future<bool> prepare() async => allowed;

  @override
  Future<void> saveSession(Map<String, Object?> session) async => sessions.add(session);

  @override
  Future<void> start() async => starts++;

  @override
  Future<void> stop() async => stops++;

  @override
  Future<void> select(String id) async {}

  @override
  Future<String> logs() async => '12:00:00 [Warning] core: Xray 26.12.22 started';

  @override
  Future<Map<String, Object?>> usage() async => usageData;

  @override
  Future<List<InstalledApp>> apps() async => [...appList];

  @override
  Future<Uint8List?> appIcon(String package) async => null;
}

/// Fields of a VLESS profile.
Map<String, Object?> vpnFields(String name, {String address = '203.0.113.5', int port = 443}) => {
  'protocol': 'vless',
  'name': name,
  'address': address,
  'port': port,
  'credential': '11111111-1111-4111-8111-111111111111',
  'transport': 'xhttp',
  'security': 'reality',
  'serverName': 'www.microsoft.com',
};

/// Status of a session connected to the profile [id].
VpnStatus connectedTo(String id, {bool onReserve = false, Map<String, int> reserves = const {}}) => VpnStatus.fromJson({
  'state': 'running',
  'core': {
    'phase': 'connected',
    'active': id,
    'reserve': onReserve,
    'since': DateTime.now().subtract(const Duration(hours: 1, minutes: 12, seconds: 47)).millisecondsSinceEpoch,
    'down': 3075000,
    'up': 387500,
    'downTotal': 1932735283,
    'upTotal': 224395264,
    'ads': 128,
    'address': '203.0.113.24',
    'country': 'NL',
    'latency': {id: 42, ...reserves},
    'events': [
      {'time': DateTime.now().millisecondsSinceEpoch, 'kind': 'connected', 'node': id},
    ],
  },
});
