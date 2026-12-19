import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'src/app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(_fontLicenses);
  runApp(const KitsuneApp());
}

Stream<LicenseEntry> _fontLicenses() async* {
  const fonts = {'Inter': 'Inter', 'Space Grotesk': 'SpaceGrotesk', 'JetBrains Mono': 'JetBrainsMono'};
  for (final MapEntry(key: name, value: file) in fonts.entries) {
    final text = await rootBundle.loadString('assets/licenses/$file-OFL.txt');
    yield LicenseEntryWithLineBreaks([name], text);
  }
}
