import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'l10n/app_strings.dart';
import 'state/server_store.dart';
import 'state/vpn_store.dart';
import 'theme/kitsune_theme.dart';
import 'ui/screens/shell_screen.dart';

/// Root widget: theme, localization and the stores.
class KitsuneApp extends StatefulWidget {
  const KitsuneApp({super.key});

  @override
  State<KitsuneApp> createState() => _KitsuneAppState();
}

class _KitsuneAppState extends State<KitsuneApp> {
  final ServerStore _store = ServerStore();
  final VpnStore _vpn = VpnStore();

  @override
  void initState() {
    super.initState();
    unawaited(_store.load());
    unawaited(_vpn.load());
  }

  @override
  void dispose() {
    _store.dispose();
    _vpn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => StoreScope(
    store: _store,
    child: VpnScope(
      store: _vpn,
      child: MaterialApp(
        onGenerateTitle: (context) => AppStrings.of(context).appName,
        debugShowCheckedModeBanner: false,
        theme: buildKitsuneTheme(),
        supportedLocales: AppStrings.supportedLocales,
        localizationsDelegates: const [AppStrings.delegate, ...GlobalMaterialLocalizations.delegates],
        localeResolutionCallback: resolveLocale,
        home: const ShellScreen(),
      ),
    ),
  );
}

/// Picks Russian for Russian-speaking devices and English for everything else.
Locale resolveLocale(Locale? device, Iterable<Locale> supported) =>
    device?.languageCode == 'ru' ? const Locale('ru') : const Locale('en');
