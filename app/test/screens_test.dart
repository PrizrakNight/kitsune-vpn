import 'package:flutter_test/flutter_test.dart';
import 'package:kitsune/src/app.dart';
import 'package:kitsune/src/l10n/app_strings.dart';
import 'package:kitsune/src/models/install_options.dart';
import 'package:kitsune/src/models/security.dart';
import 'package:kitsune/src/models/server.dart';
import 'package:kitsune/src/services/client_manager.dart';
import 'package:kitsune/src/services/security_auditor.dart';
import 'package:kitsune/src/services/server_access.dart';
import 'package:kitsune/src/services/server_repository.dart';
import 'package:kitsune/src/services/ssh_client.dart';
import 'package:kitsune/src/state/server_store.dart';
import 'package:kitsune/src/state/vpn_store.dart';
import 'package:kitsune/src/theme/kitsune_theme.dart';
import 'package:kitsune/src/ui/screens/add_server_screen.dart';
import 'package:kitsune/src/ui/screens/fix_wizard_screen.dart';
import 'package:kitsune/src/ui/screens/home_screen.dart';
import 'package:kitsune/src/ui/screens/install_options_screen.dart';
import 'package:kitsune/src/ui/screens/install_screen.dart';
import 'package:kitsune/src/ui/screens/onboarding_view.dart';
import 'package:kitsune/src/ui/screens/security_result_screen.dart';
import 'package:kitsune/src/ui/screens/security_screen.dart';
import 'package:kitsune/src/ui/screens/server_screen.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_vpn_platform.dart';

class _MemoryRepository extends ServerRepository {
  _MemoryRepository(this.servers);

  List<Server> servers;

  @override
  Future<List<Server>> load() async => servers;

  @override
  Future<void> save(List<Server> servers) async => this.servers = servers;
}

class _OfflineAccess extends ServerAccess {
  const _OfflineAccess();

  @override
  Future<SshConnection> connect(Server server, {void Function(ConnectStage stage)? onStage}) async =>
      throw const SshException(SshFailure.unreachable);
}

class _FakeClients extends ClientManager {
  const _FakeClients();

  @override
  Future<ServerSummary> list(Server server) async => _summary;

  @override
  Future<ClientProfile> add(Server server, String name, {DateTime? expires}) async =>
      _summary.clients.first.copyWithName(name);

  @override
  Future<void> revoke(Server server, String id) async {}
}

extension on ClientProfile {
  ClientProfile copyWithName(String name) => ClientProfile.fromJson({...toJson(), 'id': 'new', 'name': name});
}

class _FakeAuditor extends SecurityAuditor {
  const _FakeAuditor();

  @override
  Future<SecurityReport> audit(Server server) async => _report;

  @override
  Stream<AuditEvent> auditStream(Server server) async* {
    for (final check in _report.checks) {
      yield AuditCheckFound(check);
    }
    yield AuditFinished(_report);
  }

  @override
  Future<FixResult> apply(
    Server server,
    String id, {
    void Function(bool reconnecting)? onReconnecting,
    void Function(String line)? onProgress,
  }) async => _fixResult;

  @override
  Future<FixResult> undo(Server server, String id) async => _fixResult;
}

const _fixResult = FixResult(ok: true, code: 'fixed', message: 'Done', needsConfirm: false, rollbackIn: 0, args: {});

final _report = SecurityReport.fromJson({
  'score': 62,
  'checks': [
    {
      'id': 'ssh_password',
      'status': 'issue',
      'severity': 'high',
      'area': 'ssh',
      'fixable': true,
      'risky': true,
      'title': 'Password sign-in is enabled',
      'detail': 'Bots try passwords.',
    },
    {
      'id': 'open_ports',
      'status': 'issue',
      'severity': 'mid',
      'area': 'network',
      'fixable': true,
      'risky': true,
      'title': 'Open ports',
      'detail': 'Reachable services.',
      'args': {'ports': '8080, 9000', 'services': 'nginx, node'},
    },
    {
      'id': 'ssh_port',
      'status': 'issue',
      'severity': 'low',
      'area': 'ssh',
      'fixable': false,
      'risky': false,
      'title': 'SSH on port 22',
      'detail': 'Advice.',
    },
    {
      'id': 'firewall',
      'status': 'ok',
      'severity': '-',
      'area': 'network',
      'fixable': false,
      'risky': false,
      'title': 'Firewall is on',
      'detail': '',
    },
  ],
});

final _summary = ServerSummary.fromJson({
  'server_ip': '203.0.113.10',
  'domain': '',
  'reality_sni': 'www.example.com',
  'adblock': true,
  'hysteria': true,
  'clients': [
    for (final (i, name) in ['phone', "Mom's tablet with a rather long name", 'tablet-for-the-kids'].indexed)
      {
        'id': 'c$i',
        'name': name,
        'created': 1797700000,
        'expires': i == 1 ? 1797800000 : 0,
        'active': i != 2,
        'vless': 'vless://00000000-0000-0000-0000-000000000000@203.0.113.10:443?security=reality#Kitsune',
        'hysteria2': 'hysteria2://$name:secret@203.0.113.10:443/?sni=example.com',
        'subscription_url': '',
        'smart_json': {'outbounds': <Object?>[]},
        'full_json': {'outbounds': <Object?>[]},
      },
  ],
  'verify': [
    {'status': 'ok', 'code': 'tunnel_ok', 'text': 'Tunnel works', 'args': <String, Object?>{}},
    {'status': 'warn', 'code': 'site_slow', 'text': 'A test site answered slowly', 'args': <String, Object?>{}},
    {'status': 'fail', 'code': 'hy_failed', 'text': 'Hysteria2 did not answer', 'args': <String, Object?>{}},
  ],
});

Server _server(String id, ServerStatus status, {bool withSummary = false}) => Server(
  id: id,
  host: '203.0.113.$id',
  port: 22,
  username: 'root',
  privateKeyPem: '',
  publicKeyBody: '',
  name: 'server-with-a-rather-long-hostname-$id',
  status: status,
  options: const InstallOptions(domain: 'vpn.example.com'),
  summary: withSummary ? _summary : null,
  securityScore: withSummary ? 62 : null,
);

final _servers = [
  _server('1', ServerStatus.ready, withSummary: true),
  _server('2', ServerStatus.installing),
  _server('3', ServerStatus.failed),
  _server('4', ServerStatus.added),
];

Future<ServerStore> _pump(WidgetTester tester, Widget screen, {required Locale locale, List<Server>? servers}) async {
  tester.view.physicalSize = const Size(360, 720);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final store = ServerStore(repository: _MemoryRepository([...?servers]));
  await store.load();
  await tester.pumpWidget(
    StoreScope(
      store: store,
      child: VpnScope(
        store: VpnStore(platform: FakeVpnPlatform()),
        child: MaterialApp(
          theme: buildKitsuneTheme(),
          locale: locale,
          supportedLocales: AppStrings.supportedLocales,
          localizationsDelegates: const [AppStrings.delegate, ...GlobalMaterialLocalizations.delegates],
          localeResolutionCallback: resolveLocale,
          home: screen,
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  return store;
}

void main() {
  for (final locale in AppStrings.supportedLocales) {
    group('screens render without layout errors (${locale.languageCode})', () {
      testWidgets('onboarding', (tester) async {
        await _pump(tester, const OnboardingView(), locale: locale);
        expect(find.text('KITSUNE'), findsOneWidget);
      });

      testWidgets('server list', (tester) async {
        await _pump(tester, const HomeScreen(), locale: locale, servers: _servers);
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -600));
        await tester.pump();
      });

      testWidgets('add server, both sign-in methods', (tester) async {
        await _pump(tester, const AddServerScreen(), locale: locale);
        final s = AppStrings.of(tester.element(find.byType(AddServerScreen)));
        await tester.tap(find.text(s.methodKey));
        await tester.pump();
        expect(find.text(s.pasteFromClipboard), findsOneWidget);
        await tester.tap(find.text(s.checkAndContinue));
        await tester.pump();
        expect(find.text(s.fieldRequired), findsWidgets);

        await tester.tap(find.text(s.methodOtherPhone));
        await tester.pump();
        await tester.enterText(find.byType(TextFormField).first, '203.0.113.7');
        await tester.tap(find.text(s.getAccessCode));
        await tester.pump();
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -800));
        await tester.pump();
        expect(find.textContaining('ssh-ed25519 AAAAC3NzaC1lZDI1NTE5'), findsOneWidget);
        expect(find.text(s.connect), findsOneWidget);
      });

      testWidgets('install options', (tester) async {
        await _pump(
          tester,
          const InstallOptionsScreen(serverId: '4'),
          locale: locale,
          servers: _servers,
        );
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
        await tester.pump();
      });

      testWidgets('install progress reports an unreachable server', (tester) async {
        await _pump(
          tester,
          const InstallScreen(serverId: '2', attach: true, access: _OfflineAccess()),
          locale: locale,
          servers: _servers,
        );
        await tester.pump();
        final s = AppStrings.of(tester.element(find.byType(InstallScreen)));
        expect(find.text(s.retry), findsOneWidget);
      });

      testWidgets('ready server: configs, formats, new config and device', (tester) async {
        await _pump(
          tester,
          const ServerScreen(serverId: '1', clients: _FakeClients()),
          locale: locale,
          servers: _servers,
        );
        await tester.pump();
        final s = AppStrings.of(tester.element(find.byType(ServerScreen)));
        expect(find.text(s.expired), findsOneWidget);

        await tester.tap(find.text('phone'));
        await tester.pumpAndSettle();
        for (final label in [s.formatFull, s.formatLink, s.formatSmart]) {
          await tester.tap(find.text(label));
          await tester.pump();
        }
        await tester.tap(find.text(s.copyConfig));
        await tester.pump();
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();

        await tester.tap(find.text(s.addClient));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).last, 'Guest');
        await tester.tap(find.text(s.validity3Days));
        await tester.pump();
        await tester.tap(find.text(s.create));
        await tester.pumpAndSettle();
        expect(find.text('Guest'), findsWidgets);
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();

        await tester.tap(find.byIcon(Icons.more_vert));
        await tester.pumpAndSettle();
        await tester.tap(find.text(s.addDevice));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).last, 'not a key');
        await tester.tap(find.widgetWithText(TextButton, s.addDevice));
        await tester.pump();
        expect(find.text(s.accessCodeInvalid), findsOneWidget);
        await tester.pump(const Duration(seconds: 5));
      });

      testWidgets('security audit, fix wizard and result', (tester) async {
        await _pump(
          tester,
          const SecurityScreen(serverId: '1', auditor: _FakeAuditor()),
          locale: locale,
          servers: _servers,
        );
        await tester.pump(const Duration(seconds: 2));
        final security = AppStrings.of(tester.element(find.byType(SecurityScreen)));
        expect(find.text(security.fixIssues(2)), findsOneWidget);
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -1500));
        await tester.pump(const Duration(seconds: 1));

        await _pump(
          tester,
          FixWizardScreen(serverId: '1', report: _report, auditor: const _FakeAuditor()),
          locale: locale,
          servers: _servers,
        );
        final s = AppStrings.of(tester.element(find.byType(FixWizardScreen)));
        await tester.tap(find.text(s.applyFix));
        await tester.pump();
        await tester.pump();
        expect(find.text(s.nextIssue), findsOneWidget);

        await _pump(
          tester,
          SecurityResultScreen(serverId: '1', scoreBefore: 40, applied: _report.fixable, auditor: const _FakeAuditor()),
          locale: locale,
          servers: _servers,
        );
        await tester.pump();
        await tester.tap(find.text(s.undo).first);
        await tester.pump();
        await tester.pump();
      });
    });
  }
}
