import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../l10n/app_strings.dart';
import '../../models/server.dart';
import '../../state/server_store.dart';
import '../../state/vpn_store.dart';
import '../../theme/palette.dart';
import '../widgets/common.dart';
import '../widgets/visuals.dart';
import 'home_screen.dart';
import 'install_screen.dart';
import 'onboarding_view.dart';
import 'vpn/client_settings_screen.dart';
import 'vpn/import_screen.dart';
import 'vpn/profiles_view.dart';
import 'vpn/vpn_screen.dart';

/// Actions the app can be opened with; they match the constants of `MainActivity`.
const String _openServers = 'io.github.prizraknight.kitsune.SERVERS';
const String _connect = 'io.github.prizraknight.kitsune.CONNECT';

enum _ServersTab { profiles, machines }

/// Frame of the app: the VPN, Servers and Settings tabs above a navigation bar that is always there.
class ShellScreen extends StatefulWidget {
  const ShellScreen({super.key, this.resumeInstall = true});

  /// Whether an install that was running when the app was closed opens again on launch.
  final bool resumeInstall;

  @override
  State<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends State<ShellScreen> with WidgetsBindingObserver {
  int _tab = 0;
  _ServersTab _serversTab = _ServersTab.profiles;
  List<Server>? _synced;
  StreamSubscription<String>? _opened;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _opened = VpnScope.read(context).opened.listen(_onOpened);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final servers = StoreScope.of(context);
    final vpn = VpnScope.of(context);
    if (!servers.isLoaded || !vpn.isLoaded || identical(servers.servers, _synced)) return;
    if (_synced == null) {
      _onLoaded(servers.servers);
      unawaited(vpn.refreshStale());
    }
    _synced = servers.servers;
    unawaited(vpn.syncServers(servers.servers));
  }

  /// Opens the list of machines while none is ready, and an install that the app was closed during.
  void _onLoaded(List<Server> servers) {
    if (servers.isNotEmpty && servers.every((server) => server.status != ServerStatus.ready)) {
      _tab = 1;
      _serversTab = _ServersTab.machines;
    }
    final installing = servers.where((server) => server.status == ServerStatus.installing);
    if (!widget.resumeInstall || installing.length != 1) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) openScreen(context, InstallScreen(serverId: installing.first.id, attach: true));
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _synced != null) unawaited(VpnScope.read(context).refreshStale());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_opened?.cancel());
    super.dispose();
  }

  void _onOpened(String text) {
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    switch (text) {
      case _openServers:
        setState(() => _tab = 1);
      case _connect:
        setState(() => _tab = 0);
        if (!VpnScope.read(context).status.isOn) unawaited(toggleVpn(context));
      default:
        openScreen(context, ImportScreen(text: _unwrap(text)));
    }
  }

  /// Extracts the address from links such as `kitsune://import?url=…`.
  static String _unwrap(String text) {
    final uri = Uri.tryParse(text);
    return uri != null && uri.isScheme('kitsune') ? uri.queryParameters['url'] ?? text : text;
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final servers = StoreScope.of(context);
    final vpn = VpnScope.of(context);
    if (!servers.isLoaded || !vpn.isLoaded) {
      return const Scaffold(body: Center(child: KitsuneLogo(size: 72)));
    }
    if (servers.servers.isEmpty && vpn.profiles.isEmpty) return const OnboardingView();

    final picker = Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: SegmentedPicker<_ServersTab>(
        values: _ServersTab.values,
        selected: _serversTab,
        labelOf: (tab) => tab == _ServersTab.profiles ? s.vpn.profiles : s.vpn.machines,
        onChanged: (tab) => setState(() => _serversTab = tab),
      ),
    );
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: [
          VpnScreen(onChangeServer: () => _openProfiles(vpn)),
          SafeArea(
            bottom: false,
            child: _serversTab == _ServersTab.profiles ? ProfilesView(header: picker) : HomeScreen(header: picker),
          ),
          const ClientSettingsScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (index) => setState(() => _tab = index),
        backgroundColor: const Color(0xFF0B050E),
        indicatorColor: Palette.plumSelected,
        height: 68,
        destinations: [
          NavigationDestination(icon: const Icon(Icons.power_settings_new), label: 'VPN', tooltip: ''),
          NavigationDestination(icon: const Icon(Icons.dns_outlined), label: s.servers, tooltip: ''),
          NavigationDestination(icon: const Icon(Icons.tune), label: s.vpn.settings, tooltip: ''),
        ],
      ),
    );
  }

  void _openProfiles(VpnStore vpn) {
    if (vpn.profiles.isEmpty) {
      openScreen(context, const ImportScreen());
      return;
    }
    setState(() {
      _tab = 1;
      _serversTab = _ServersTab.profiles;
    });
  }
}
