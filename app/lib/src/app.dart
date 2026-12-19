import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'l10n/app_strings.dart';
import 'state/server_store.dart';
import 'theme/kitsune_theme.dart';
import 'ui/screens/home_screen.dart';

/// Root widget: theme, localization and the server store.
class KitsuneApp extends StatefulWidget {
  const KitsuneApp({super.key});

  @override
  State<KitsuneApp> createState() => _KitsuneAppState();
}

class _KitsuneAppState extends State<KitsuneApp> {
  final ServerStore _store = ServerStore();

  @override
  void initState() {
    super.initState();
    unawaited(_store.load());
  }

  @override
  void dispose() {
    _store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => StoreScope(
    store: _store,
    child: MaterialApp(
      onGenerateTitle: (context) => AppStrings.of(context).appName,
      debugShowCheckedModeBanner: false,
      theme: buildKitsuneTheme(),
      supportedLocales: AppStrings.supportedLocales,
      localizationsDelegates: const [AppStrings.delegate, ...GlobalMaterialLocalizations.delegates],
      localeResolutionCallback: resolveLocale,
      builder: (context, child) => MaterialUiCompatibilityBridge(child: child!),
      home: const HomeScreen(),
    ),
  );
}

/// Picks Russian for Russian-speaking devices and English for everything else.
Locale resolveLocale(Locale? device, Iterable<Locale> supported) =>
    device?.languageCode == 'ru' ? const Locale('ru') : const Locale('en');
