import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsune/src/app.dart';
import 'package:kitsune/src/l10n/app_strings.dart';
import 'package:kitsune/src/l10n/strings_ru.dart';
import 'package:kitsune/src/ui/screens/add_server_screen.dart';
import 'package:kitsune/src/ui/screens/install_options_screen.dart';
import 'package:kitsune/src/ui/screens/vpn/import_screen.dart';
import 'package:kitsune/src/models/install_event.dart';
import 'package:kitsune/src/models/install_options.dart';
import 'package:kitsune/src/models/security.dart';
import 'package:kitsune/src/models/server.dart';
import 'package:kitsune/src/models/vpn_status.dart';
import 'package:kitsune/src/services/client_manager.dart';
import 'package:kitsune/src/services/installer.dart';
import 'package:kitsune/src/services/security_auditor.dart';
import 'package:kitsune/src/services/server_access.dart';
import 'package:kitsune/src/services/server_repository.dart';
import 'package:kitsune/src/services/ssh_client.dart';
import 'package:kitsune/src/services/vpn_platform.dart';
import 'package:kitsune/src/state/server_store.dart';
import 'package:kitsune/src/state/vpn_store.dart';
import 'package:kitsune/src/theme/kitsune_theme.dart';
import 'package:kitsune/src/ui/screens/fix_wizard_screen.dart';
import 'package:kitsune/src/ui/screens/home_screen.dart';
import 'package:kitsune/src/ui/screens/install_screen.dart';
import 'package:kitsune/src/ui/screens/onboarding_view.dart';
import 'package:kitsune/src/ui/screens/security_screen.dart';
import 'package:kitsune/src/ui/screens/server_screen.dart';
import 'package:kitsune/src/ui/screens/shell_screen.dart';
import 'package:kitsune/src/ui/screens/vpn/connection_screen.dart';
import 'package:kitsune/src/ui/screens/vpn/routing_screen.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_vpn_platform.dart';

/// Renders the README screenshots into `docs/screenshots` with demo data.
///
/// Runs only with `KITSUNE_SCREENSHOTS=1` and `--update-goldens`:
/// `KITSUNE_SCREENSHOTS=1 flutter test --update-goldens test/screenshots_test.dart`
void main() {
  final skip = Platform.environment['KITSUNE_SCREENSHOTS'] == null ? 'KITSUNE_SCREENSHOTS is not set' : null;

  setUpAll(() async {
    if (skip == null) await _loadFonts();
  });

  testWidgets('flow', (tester) async {
    Future<void> settle() async {
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 150));
      }
    }

    Future<void> shot(String name) async {
      await settle();
      await _capture(tester, 'flow-$name');
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    }

    const s = RuStrings();
    await _show(tester, const OnboardingView());
    await tester.pump(const Duration(seconds: 2));
    await shot('01');
    await _show(tester, const OnboardingView());
    await tester.tap(find.text(s.whichVps));
    await shot('02');
    await _show(tester, const AddServerScreen());
    await shot('03');
    final fresh = [_server('n', '203.0.113.24', '203.0.113.24', ServerStatus.added)];
    await _show(tester, const InstallOptionsScreen(serverId: 'n'), servers: fresh);
    await shot('04');
    await _show(
      tester,
      const InstallScreen(serverId: 'n', attach: true, access: _DemoAccess(), installer: _DemoInstaller()),
      servers: fresh,
    );
    await shot('05');
    await _show(
      tester,
      const ServerScreen(serverId: 'ams', clients: _DemoClients()),
      servers: _servers,
      vpn: await _ownVpn(),
    );
    await shot('06');

    Future<VpnStore> store(List<String> names, {bool on = false}) async {
      final platform = _FlowPlatform();
      final store = VpnStore(platform: platform);
      await store.load();
      final ids = store.add([for (final name in names) vpnFields(name)]);
      if (on) platform.controller.add(connectedTo(ids.first));
      return store;
    }

    const own = ['Amsterdam · XHTTP', 'Amsterdam · Hysteria2'];
    await _show(tester, const ShellScreen(resumeInstall: false), vpn: await store(own));
    await shot('07');
    await _show(tester, const ShellScreen(resumeInstall: false), vpn: await store(own, on: true));
    await shot('08');
    await _show(tester, const ImportScreen(), vpn: await store(const []));
    await shot('09');
    await _show(
      tester,
      const ImportScreen(text: 'vless://8f2c1d…e41@198.51.100.7:443?type=xhttp&security=reality&sni=www.microsoft.com#Друг'),
      vpn: await store(const []),
    );
    await shot('10');
    await _show(tester, const ShellScreen(resumeInstall: false), vpn: await store(const ['Друг'], on: true));
    await shot('11');
    await _show(tester, const ShellScreen(resumeInstall: false), servers: fresh, vpn: await store(const []));
    await shot('12');
    await _show(tester, const ShellScreen(resumeInstall: false), servers: fresh, vpn: await store(const []));
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('VPN')));
    await shot('13');
    await _show(tester, const ShellScreen(resumeInstall: false), vpn: await store(const ['Друг'], on: true));
    await tester.tap(find.text(s.servers));
    await settle();
    await tester.tap(find.text(s.vpn.machines));
    await shot('14');
  }, skip: skip != null);
}

const Size _screen = Size(390, 844);
const double _pixelRatio = 2;

/// A client that knows the demo servers and is not connected yet.
Future<VpnStore> _ownVpn() async {
  final store = VpnStore(platform: FakeVpnPlatform());
  await store.load();
  await store.syncServers(_servers);
  return store;
}

/// A client connected to the first of four profiles, with some traffic behind it.
Future<VpnStore> _demoVpn() async {
  final platform = FakeVpnPlatform(
    appList: const [
      InstalledApp(package: 'org.bank', name: 'Bank', system: false),
      InstalledApp(package: 'org.maps', name: 'Maps', system: false),
      InstalledApp(package: 'org.video', name: 'Video', system: false),
    ],
  );
  final store = VpnStore(platform: platform);
  await store.load();
  final ids = store.add([
    vpnFields('Amsterdam · XHTTP'),
    {...vpnFields('Amsterdam · Hysteria2'), 'protocol': 'hysteria2', 'transport': '', 'security': 'tls'},
    vpnFields('Helsinki · XHTTP', address: '203.0.113.80'),
    vpnFields('From a friend', address: '198.51.100.7'),
  ]);
  for (final (i, latency) in [42, 47, 61, 238].indexed) {
    platform.latency[ids[i]] = latency;
    if (i < 3) store.setInSwap(ids[i], true);
  }
  await store.measure();
  store.change({
    'bypassApps': ['org.bank'],
  });
  final status = connectedTo(ids.first, reserves: {ids[1]: 47, ids[2]: 61});
  for (var i = 0; i < VpnStore.historyLength; i++) {
    final wave = 1 + math.sin(i / 5) * 0.5 + math.sin(i / 1.7) * 0.15;
    platform.controller.add(
      VpnStatus(
        phase: VpnPhase.connected,
        activeId: status.activeId,
        down: (status.down * wave * i / VpnStore.historyLength).round(),
        up: (status.up * wave).round(),
      ),
    );
  }
  platform.controller.add(status);
  return store;
}

Future<void> _show(WidgetTester tester, Widget screen, {List<Server> servers = const [], VpnStore? vpn}) async {
  debugDisableShadows = false;
  addTearDown(() => debugDisableShadows = true);
  tester.view.physicalSize = _screen * _pixelRatio;
  tester.view.devicePixelRatio = _pixelRatio;
  addTearDown(tester.view.reset);

  final store = ServerStore(repository: _MemoryRepository([...servers]));
  await store.load();
  await tester.pumpWidget(
    StoreScope(
      store: store,
      child: VpnScope(
        store: vpn ?? VpnStore(platform: FakeVpnPlatform()),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildKitsuneTheme(),
          locale: const Locale('ru'),
          supportedLocales: AppStrings.supportedLocales,
          localizationsDelegates: const [AppStrings.delegate, ...GlobalMaterialLocalizations.delegates],
          localeResolutionCallback: resolveLocale,
          home: screen,
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

/// Waits until every image on screen is decoded, then saves the screen as [name].
Future<void> _capture(WidgetTester tester, String name) async {
  await tester.runAsync(() async {
    for (final element in find.byType(Image).evaluate()) {
      await precacheImage((element.widget as Image).image, element);
    }
  });
  await tester.pump();
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('../../docs/screenshots/$name.png'));
}

/// Loads the app fonts and Material icons; widget tests otherwise draw every glyph as a box.
Future<void> _loadFonts() async {
  const families = {
    'Inter': ['Inter-Regular', 'Inter-Medium', 'Inter-SemiBold'],
    'SpaceGrotesk': ['SpaceGrotesk-Medium', 'SpaceGrotesk-Bold'],
    'JetBrainsMono': ['JetBrainsMono-Regular', 'JetBrainsMono-Medium'],
  };
  for (final MapEntry(key: family, value: files) in families.entries) {
    final loader = FontLoader(family);
    for (final file in files) {
      loader.addFont(_fontData('assets/fonts/$file.ttf'));
    }
    await loader.load();
  }
  final materialFonts = Directory('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts');
  final roboto = FontLoader('Roboto');
  for (final file in materialFonts.listSync().whereType<File>().where((f) => f.path.contains('/Roboto-'))) {
    roboto.addFont(_fontData(file.path));
  }
  await roboto.load();
  final icons = '${materialFonts.path}/MaterialIcons-Regular.otf';
  for (final family in ['MaterialIcons', 'packages/material_ui/MaterialIcons']) {
    await (FontLoader(family)..addFont(_fontData(icons))).load();
  }
}

Future<ByteData> _fontData(String path) async => ByteData.sublistView(await File(path).readAsBytes());

class _MemoryRepository extends ServerRepository {
  _MemoryRepository(this.servers);

  List<Server> servers;

  @override
  Future<List<Server>> load() async => servers;

  @override
  Future<void> save(List<Server> servers) async => this.servers = servers;
}

class _DemoClients extends ClientManager {
  const _DemoClients();

  @override
  Future<ServerSummary> list(Server server) async => _summary;
}

class _DemoAuditor extends SecurityAuditor {
  const _DemoAuditor();

  @override
  Stream<AuditEvent> auditStream(Server server) async* {
    for (final check in _report.checks) {
      yield AuditCheckFound(check);
    }
    yield AuditFinished(_report);
  }
}

/// A connection that is never used: the demo installer below does not touch it.
class _DemoConnection implements SshConnection {
  @override
  void close() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _DemoAccess extends ServerAccess {
  const _DemoAccess();

  @override
  Future<SshConnection> connect(Server server, {void Function(ConnectStage stage)? onStage}) async {
    onStage?.call(ConnectStage.ready);
    return _DemoConnection();
  }
}

/// Replays an install that is busy with the firewall step.
class _DemoInstaller extends Installer {
  const _DemoInstaller();

  @override
  Stream<InstallEvent> follow(SshConnection connection) async* {
    const steps = {
      'step_preflight': 2,
      'step_packages': 26,
      'step_network': 1,
      'step_xray_install': 15,
      'step_secrets': 1,
      'step_xray_config': 2,
      'step_hysteria': 5,
    };
    var index = 0;
    for (final MapEntry(key: id, value: seconds) in steps.entries) {
      index++;
      yield StepStarted(index: index, total: 11, id: id, title: id, skippable: false);
      yield StepFinished(index: index, id: id, seconds: seconds, notes: const []);
    }
    yield const StepStarted(index: 8, total: 11, id: 'step_firewall', title: 'Firewall', skippable: true);
    yield const StepActivity(index: 8, text: '> ufw allow 443/tcp');
    await Completer<void>().future;
  }
}

ClientProfile _client(String id, String name, {int expires = 0}) => ClientProfile.fromJson({
  'id': id,
  'name': name,
  'created': 1797700000,
  'expires': expires,
  'active': true,
  'vless': 'vless://00000000-0000-0000-0000-000000000000@203.0.113.24:443?security=reality#Kitsune',
  'hysteria2': 'hysteria2://$id:demo@203.0.113.24:443/?sni=example.com',
  'subscription_url': '',
  'smart_json': {'outbounds': <Object?>[]},
  'full_json': {'outbounds': <Object?>[]},
});

final _summary = ServerSummary.fromJson({
  'server_ip': '203.0.113.24',
  'domain': '',
  'reality_sni': 'www.example.com',
  'adblock': true,
  'hysteria': true,
  'clients': [
    _client('main', 'My phone').toJson(),
    _client('laptop', 'Laptop').toJson(),
    _client(
      'guest',
      'Guest',
      expires: DateTime.now().add(const Duration(days: 3)).millisecondsSinceEpoch ~/ 1000,
    ).toJson(),
  ],
  'verify': [
    for (final (code, args) in [
      ('svc_xray', <String, Object?>{}),
      ('tunnel_xhttp', <String, Object?>{'seconds': '0.31'}),
      ('adblock', <String, Object?>{}),
      ('masquerade', <String, Object?>{}),
      ('tunnel_hy2', <String, Object?>{}),
      ('firewall', <String, Object?>{}),
    ])
      {'status': 'ok', 'code': code, 'text': code, 'args': args},
  ],
});

Server _server(String id, String name, String host, ServerStatus status, {ServerSummary? summary, int? score}) =>
    Server(
      id: id,
      host: host,
      port: 22,
      username: 'root',
      privateKeyPem: '',
      publicKeyBody: '',
      name: name,
      status: status,
      options: const InstallOptions(),
      summary: summary,
      securityScore: score,
    );

final _servers = [
  _server('ams', 'Amsterdam', '203.0.113.24', ServerStatus.ready, summary: _summary, score: 94),
  _server('hel', 'Helsinki', '198.51.100.7', ServerStatus.installing),
];

Map<String, Object?> _check(
  String id,
  String area, {
  String severity = '-',
  bool fixable = false,
  Map<String, Object?>? args,
}) => {
  'id': id,
  'status': severity == '-' ? 'ok' : 'issue',
  'severity': severity,
  'area': area,
  'fixable': fixable,
  'risky': false,
  'title': id,
  'detail': '',
  'args': ?args,
};

final _report = SecurityReport.fromJson({
  'score': 82,
  'checks': [
    _check('pending_updates', 'updates', severity: 'mid', fixable: true, args: {'count': '12', 'security': '5'}),
    _check('journald', 'privacy', severity: 'mid', fixable: true),
    _check('ssh_port', 'ssh', severity: 'low'),
    _check('ssh_password', 'ssh'),
    _check('foreign_keys', 'ssh'),
    _check('firewall', 'network'),
    _check('open_ports', 'network'),
    _check('fail2ban', 'ssh'),
    _check('auto_updates', 'updates'),
    _check('xray_logs', 'privacy'),
    _check('secret_files', 'vpn'),
    _check('vpn_updates', 'vpn'),
    _check('geodata', 'vpn'),
    _check('time_sync', 'system'),
  ],
});

class _FlowPlatform extends FakeVpnPlatform {
  @override
  Future<ImportResult> import(String text) async => text.startsWith('vless://')
      ? ImportResult([vpnFields('Друг', address: '198.51.100.7')], 0)
      : const ImportResult([], 0);
}
