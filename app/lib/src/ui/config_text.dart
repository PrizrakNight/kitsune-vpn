import 'dart:convert';

import '../models/server.dart';

/// Client config formats offered for copying.
enum ConfigFormat { smart, full, link }

/// Text to place on the clipboard for [profile] in [format].
String configText(ClientProfile profile, ConfigFormat format) => switch (format) {
  ConfigFormat.smart => const JsonEncoder.withIndent('  ').convert(profile.smartConfig),
  ConfigFormat.full => const JsonEncoder.withIndent('  ').convert(profile.fullConfig),
  ConfigFormat.link => profile.vlessLink,
};
