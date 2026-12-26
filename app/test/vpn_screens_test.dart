import 'package:flutter_test/flutter_test.dart';
import 'package:kitsune/src/app.dart';
import 'package:kitsune/src/l10n/app_strings.dart';
import 'package:kitsune/src/models/server.dart';
import 'package:kitsune/src/models/vpn_status.dart';
import 'package:kitsune/src/services/server_repository.dart';
import 'package:kitsune/src/services/vpn_platform.dart';
import 'package:kitsune/src/state/server_store.dart';
import 'package:kitsune/src/state/vpn_store.dart';
import 'package:kitsune/src/theme/kitsune_theme.dart';
import 'package:kitsune/src/ui/screens/add_server_screen.dart';
import 'package:kitsune/src/ui/screens/home_screen.dart';
import 'package:kitsune/src/ui/screens/install_options_screen.dart';
import 'package:kitsune/src/ui/screens/server_screen.dart';
import 'package:kitsune/src/ui/screens/shell_screen.dart';
import 'package:kitsune/src/ui/screens/vpn/advanced_settings_screen.dart';
import 'package:kitsune/src/ui/screens/vpn/connection_screen.dart';
import 'package:kitsune/src/ui/screens/vpn/import_screen.dart';
import 'package:kitsune/src/ui/screens/vpn/logs_screen.dart';
import 'package:kitsune/src/ui/screens/vpn/profile_edit_screen.dart';
import 'package:kitsune/src/ui/screens/vpn/profile_screen.dart';
import 'package:kitsune/src/ui/screens/vpn/routing_screen.dart';
import 'package:kitsune/src/ui/screens/vpn/rules_screen.dart';
import 'package:kitsune/src/ui/screens/vpn/usage_screen.dart';
import 'package:kitsune/src/ui/widgets/common.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_vpn_platform.dart';

class _Servers extends ServerRepository {
  _Servers(this.servers);

  final List<Server> servers;

  @override
  Future<List<Server>> load() async => servers;

  @override
  Future<void> save(List<Server> servers) async {}
}

const List<InstalledApp> _apps = [
  InstalledApp(package: 'org.bank', name: 'Bank with a rather long name for a phone', system: false),
  InstalledApp(package: 'org.video', name: 'Video', system: false),
];

Server _machine(ServerStatus status) => Server(
  id: 's1',
  host: '203.0.113.9',
  port: 22,
  username: 'root',
  privateKeyPem: '',
  publicKeyBody: '',
  name: 'Amsterdam',
  status: status,
  summary: status == ServerStatus.ready
      ? ServerSummary.fromJson({
          'clients': [
            {'id': 'main', 'name': 'main', 'vless': 'a=203.0.113.9:443', 'hysteria2': 'b=203.0.113.9:8443'},
          ],
        })
      : null,
);

void main() {
  late FakeVpnPlatform platform;
  late VpnStore vpn;

  Future<void> show(
    WidgetTester tester,
    Widget screen, {
    Locale locale = const Locale('en'),
    List<Server> machines = const [],
  }) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final servers = ServerStore(repository: _Servers(machines));
    await servers.load();
    await tester.pumpWidget(
      StoreScope(
        store: servers,
        child: VpnScope(
          store: vpn,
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
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// Runs [body] with a fresh store, which has to be created inside of the test to follow its clock.
  void testVpn(String description, Future<void> Function(WidgetTester tester) body) {
    testWidgets(description, (tester) async {
      platform = FakeVpnPlatform(
        appList: _apps,
        usageData: {
          '2026-01-30': {
            'gone': [1048576, 1024],
          },
          '2026-01-31': {
            'gone': [5242880, 4096],
          },
        },
      );
      vpn = VpnStore(platform: platform);
      await vpn.load();
      vpn.add([
        vpnFields('Amsterdam · XHTTP'),
        vpnFields('A friend with a very long config name to cut', address: 'b.example'),
      ]);
      await body(tester);
    });
  }

  /// Scrolls the screen to its end, so that everything on it gets laid out.
  Future<void> scrollThrough(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -400), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.takeException(), isNull);
  }

  for (final locale in AppStrings.supportedLocales) {
    group('fits a small phone in ${locale.languageCode}:', () {
      final screens = <String, Widget Function()>{
        'shell': () => const ShellScreen(),
        'connection': () => const ConnectionScreen(),
        'import': () => const ImportScreen(text: 'x=203.0.113.7:443'),
        'profile': () => ProfileScreen(profileId: vpn.profiles.first.id),
        'edit': () => ProfileEditScreen(profile: vpn.profiles.first),
        'routing': () => const RoutingScreen(),
        'rules': () => const RulesScreen(),
        'rule': () => const RuleEditScreen(),
        'advanced': () => const AdvancedSettingsScreen(),
        'logs': () => const LogsScreen(),
        'usage': () => const UsageScreen(),
      };
      for (final MapEntry(key: name, value: build) in screens.entries) {
        testVpn(name, (tester) async {
          vpn.change({
            'localProxy': true,
            'fragment': true,
            'rules': [
              {
                'name': 'Work',
                'outbound': 'direct',
                'domains': ['domain:example.org'],
              },
            ],
          });
          platform.controller.add(connectedTo(vpn.profiles.first.id, onReserve: true));
          await show(tester, build(), locale: locale);
          await scrollThrough(tester);
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(seconds: 1));
        });
      }
    });
  }

  testVpn('connects and disconnects with the button', (tester) async {
    await show(tester, const ShellScreen());
    expect(find.text('Not connected'), findsOneWidget);
    await tester.tap(find.text('CONNECT'));
    await tester.pump();
    expect(platform.starts, 1);
    platform.controller.add(connectedTo(vpn.profiles.first.id));
    await tester.pump();
    expect(find.text('Protected'), findsOneWidget);
    expect(find.text('24.6 Mbit/s'), findsOneWidget);
    await tester.tap(find.text('DISCONNECT'));
    await tester.pump();
    expect(platform.stops, 1);
    await tester.pump(const Duration(seconds: 1));
  });

  testVpn('explains why it cannot connect', (tester) async {
    platform.allowed = false;
    await show(tester, const ShellScreen());
    await tester.tap(find.text('CONNECT'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('Android did not allow'), findsOneWidget);
    await tester.pump(const Duration(seconds: 11));
  });

  testVpn('keeps the navigation bar on every tab', (tester) async {
    await show(tester, const ShellScreen());
    for (final tab in ['Servers', 'Settings', 'VPN']) {
      await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(tab)));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(NavigationBar), findsOneWidget);
    }
    await tester.pump(const Duration(seconds: 1));
  });

  testVpn('opens the import with the link the app was started with', (tester) async {
    await show(tester, const ShellScreen());
    platform.controller.add('new=203.0.113.8:443');
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(find.byType(ImportScreen), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Only add'), 200, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.text('Only add'));
    await tester.pump();
    await tester.tap(find.text('Only add'));
    await tester.pump(const Duration(seconds: 1));
    expect(vpn.profiles.last.name, 'new');
    await tester.pump(const Duration(seconds: 5));
  });

  testVpn('shows the welcome screen until there is something to connect to', (tester) async {
    vpn.remove([for (final profile in vpn.profiles) profile.id]);
    await show(tester, const ShellScreen());
    expect(find.text('I already have a config'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testVpn('leads to the unfinished installation instead of a foreign config', (tester) async {
    vpn.remove([for (final profile in vpn.profiles) profile.id]);
    await show(tester, const ShellScreen(), machines: [_machine(ServerStatus.added)]);
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('VPN')));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('FINISH SETUP'));
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(find.byType(InstallOptionsScreen), findsOneWidget);
    expect(platform.starts, 0);
  });

  testVpn('connects right from the screen of a ready server', (tester) async {
    await show(tester, const ShellScreen(), machines: [_machine(ServerStatus.ready)]);
    await tester.pump(const Duration(seconds: 1));
    openScreen(tester.element(find.byType(NavigationBar)), const ServerScreen(serverId: 's1'));
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    await tester.tap(find.text('Connect'));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(find.byType(ServerScreen), findsNothing);
    expect(find.text('Not connected'), findsOneWidget);
    expect(vpn.primary!.id, 's1:x');
    expect(platform.starts, 1);
    await tester.pump(const Duration(seconds: 12));
  });

  testVpn('invites to get a server when there are only foreign configs', (tester) async {
    await show(tester, const HomeScreen());
    await tester.tap(find.text('Add server'));
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(find.byType(AddServerScreen), findsOneWidget);
  });

  testVpn('sends an app past the VPN', (tester) async {
    await show(tester, const RoutingScreen());
    await tester.scrollUntilVisible(find.text('Video'), 200, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.text('Video'));
    await tester.pump();
    await tester.tap(find.text('Video'));
    await tester.pump(const Duration(seconds: 1));
    expect(vpn.settings.bypassApps, {'org.video'});
  });

  testVpn('says that the network is gone', (tester) async {
    platform.controller.add(const VpnStatus(phase: VpnPhase.offline));
    await show(tester, const ShellScreen());
    expect(find.text('No network'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
  });
}
