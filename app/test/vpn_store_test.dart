import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kitsune/src/models/server.dart';
import 'package:kitsune/src/models/vpn_profile.dart';
import 'package:kitsune/src/models/vpn_settings.dart';
import 'package:kitsune/src/models/vpn_status.dart';
import 'package:kitsune/src/services/subscription_client.dart';
import 'package:kitsune/src/services/vpn_platform.dart';
import 'package:kitsune/src/state/vpn_store.dart';

import 'support/fake_vpn_platform.dart';

class _FakeSubscriptions extends SubscriptionClient {
  _FakeSubscriptions(this.body);

  String body;

  @override
  Future<SubscriptionData> fetch(String url) async =>
      SubscriptionData(body: body, title: 'Friends', used: 5, total: 10);
}

Server _server(
  String id, {
  ServerStatus status = ServerStatus.ready,
  bool active = true,
  String backup = 'b=203.0.113.9:8443',
}) => Server(
  id: id,
  host: '203.0.113.9',
  port: 22,
  username: 'root',
  privateKeyPem: '',
  publicKeyBody: '',
  name: 'Amsterdam',
  status: status,
  summary: ServerSummary.fromJson({
    'clients': [
      {'id': 'main', 'name': 'main', 'active': active, 'vless': 'a=203.0.113.9:443', 'hysteria2': backup},
    ],
  }),
);

/// Longer than the delay before changes reach a running session.
const Duration _settle = Duration(seconds: 1);

void main() {
  late FakeVpnPlatform platform;
  late VpnStore store;

  /// Runs [body] with a fresh store, which has to be created inside of the test to follow its clock.
  void testStore(String description, Future<void> Function(WidgetTester tester) body) {
    testWidgets(description, (tester) async {
      platform = FakeVpnPlatform();
      store = VpnStore(platform: platform);
      addTearDown(store.dispose);
      await store.load();
      await body(tester);
    });
  }

  List<String> add(int count) =>
      store.add([for (var i = 0; i < count; i++) vpnFields('n$i', address: '203.0.113.${i + 1}')]);
  List<Object?> nodeIds(Map<String, Object?> session) => [
    for (final node in (session['core']! as Map<String, Object?>)['nodes']! as List<Object?>)
      (node! as Map<String, Object?>)['id'],
  ];

  testStore('keeps profiles, settings and the choice between launches', (tester) async {
    final ids = add(2);
    store
      ..setPrimary(ids[1])
      ..change({
        'mode': 'apps',
        'selectedApps': ['org.example'],
      });
    await tester.pump(_settle);

    final again = VpnStore(platform: platform);
    await again.load();
    expect(again.primary!.id, ids[1]);
    expect(again.settings.mode, RoutingMode.apps);
    expect(again.settings.selectedApps, {'org.example'});
    again.dispose();
  });

  testStore('puts the primary profile first and adds the Swap pool', (tester) async {
    final ids = add(3);
    store
      ..setPrimary(ids[1])
      ..setInSwap(ids[2], true)
      ..add([
        {'protocol': 'custom', 'name': 'x', 'config': '{}'},
      ]);
    expect(nodeIds(store.buildSession()), [ids[1], ids[2]]);
    store.change({'swap': false});
    expect(nodeIds(store.buildSession()), [ids[1]]);
    await tester.pump(_settle);
  });

  testStore('connects only with a permission and a valid session', (tester) async {
    expect(store.connect, throwsA(isA<VpnException>()));
    add(1);
    platform.allowed = false;
    expect(await store.connect(), isFalse);
    platform
      ..allowed = true
      ..checkError = const VpnException('bad');
    await expectLater(store.connect(), throwsA(isA<VpnException>()));
    expect(platform.starts, 0);
    platform.checkError = null;
    expect(await store.connect(), isTrue);
    expect(platform.starts, 1);
    await tester.pump(_settle);
  });

  testStore('applies several quick changes to a running session with one reconnection', (tester) async {
    final ids = add(1);
    await tester.pump(_settle);
    platform.controller.add(connectedTo(ids.single));
    store
      ..change({'ipv6': true})
      ..change({'blockAds': false})
      ..change({'mode': 'all'});
    await tester.pump(_settle);
    expect(platform.starts, 1);
    final core = platform.sessions.last['core']! as Map<String, Object?>;
    expect(core['settings'], containsPair('mode', 'all'));
  });

  testStore('follows the clients of own servers', (tester) async {
    await store.syncServers([_server('s1')]);
    expect(store.profiles.map((p) => p.id), ['s1:x', 's1:h']);
    expect(store.profiles.first.name, 'Amsterdam · XHTTP');
    store.setInSwap('s1:h', false);

    await store.syncServers([_server('s1'), _server('s2', status: ServerStatus.installing)]);
    expect(store.profiles.length, 2);
    expect(store.byId('s1:h')!.inSwap, isFalse);

    await store.syncServers([_server('s1', active: false)]);
    expect(store.profiles, isEmpty);
    await tester.pump(_settle);
  });

  testStore('reconnects when the key of the server in use changes', (tester) async {
    await store.syncServers([_server('s1')]);
    await tester.pump(_settle);
    platform.controller.add(connectedTo('s1:h'));
    await store.syncServers([_server('s1', backup: 'b=203.0.113.9:9443')]);
    await tester.pump(_settle);
    expect(platform.starts, 1);
  });

  testStore('refreshes a subscription and keeps the choices', (tester) async {
    final client = _FakeSubscriptions('a=203.0.113.1:1\nb=203.0.113.2:2');
    final store = VpnStore(platform: platform, subscriptionClient: client);
    expect(await store.addSubscription('https://example.org/list'), 2);
    expect(store.subscriptions.single.name, 'Friends');
    final kept = store.profiles.last;
    store.setInSwap(kept.id, true);

    client.body = 'renamed=203.0.113.2:2\nc=203.0.113.3:3';
    await store.refreshSubscription(store.subscriptions.single.id);
    expect(store.profiles.map((p) => p.name), ['renamed', 'c']);
    expect(store.byId(kept.id)!.inSwap, isTrue);

    client.body = 'nothing useful';
    await expectLater(store.refreshSubscription(store.subscriptions.single.id), throwsFormatException);
    expect(store.profiles.length, 2);

    store.removeSubscription(store.subscriptions.single.id);
    expect(store.profiles, isEmpty);
    await tester.pump(_settle);
    store.dispose();
  });

  testStore('measures, sorts and cleans the list', (tester) async {
    final ids = add(3);
    store.add([vpnFields('copy', address: '203.0.113.1')]);
    platform.latency.addAll({ids[0]: 90, ids[2]: 40});
    await store.measure();
    store.sortByLatency();
    expect(store.profiles.map((p) => p.name).take(2), ['n2', 'n0']);
    expect(store.removeDuplicates(), 1);
    expect(store.removeUnreachable(), 1);
    expect(store.profiles.length, 2);
    await tester.pump(_settle);
  });

  testStore('builds a chain and survives a loop in it', (tester) async {
    final ids = add(3);
    store
      ..setVia(ids[0], ids[1])
      ..setVia(ids[1], ids[2])
      ..setVia(ids[2], ids[0]);
    final via = store.node(store.byId(ids[0])!)['via']! as List<Object?>;
    expect(via.map((hop) => (hop! as Map<String, Object?>)['name']), ['n2', 'n1']);
    store.remove([ids[1]]);
    expect(store.byId(ids[0])!.viaId, isNull);
    await tester.pump(_settle);
  });

  testStore('restores a backup without touching own servers', (tester) async {
    await store.syncServers([_server('s1')]);
    add(1);
    final backup = store.exportBackup();
    expect((jsonDecode(backup) as Map<String, Object?>)['profiles'], hasLength(1));
    store.remove([store.profiles.last.id]);
    store.importBackup(backup);
    expect(store.profiles.map((p) => p.name), ['Amsterdam · XHTTP', 'Amsterdam · Hysteria2', 'n0']);
    expect(() => store.importBackup('[]'), throwsFormatException);
    await tester.pump(_settle);
  });

  testStore('protects the local proxy with a password', (tester) async {
    expect(store.settings.localPassword, isEmpty);
    store.change({'localProxy': true});
    expect(store.settings.localPassword, hasLength(16));
    await tester.pump(_settle);
  });

  test('reads the status of the service', () {
    expect(VpnStatus.fromJson({'state': 'off', 'error': 'x'}).phase, VpnPhase.off);
    expect(VpnStatus.fromJson({'state': 'failed'}).phase, VpnPhase.failed);
    final status = connectedTo('a');
    expect((status.phase, status.activeId, status.ads), (VpnPhase.connected, 'a', 128));
  });

  test('reads what a provider says about a subscription', () {
    const headers = {
      'subscription-userinfo': 'upload=1; download=2; total=100; expire=1893456000',
      'profile-title': 'base64:S2l0c3VuZQ==',
      'profile-update-interval': '12',
    };
    final data = SubscriptionData.parse('', (name) => headers[name]);
    expect((data.used, data.total, data.title, data.intervalHours), (3, 100, 'Kitsune', 12));
    expect(data.expires!.year, greaterThan(2029));
    expect(SubscriptionClient.isAllowed('https://a.example/x'), isTrue);
    expect(SubscriptionClient.isAllowed('http://a.example/x'), isFalse);
  });

  test('describes a profile', () {
    expect(VpnProfile(id: '', fields: vpnFields('x')).summary, 'VLESS · XHTTP · REALITY');
    expect(
      const VpnProfile(id: '', fields: {'protocol': 'hysteria2', 'security': 'tls', 'insecure': true}).needsPin,
      isTrue,
    );
  });
}
