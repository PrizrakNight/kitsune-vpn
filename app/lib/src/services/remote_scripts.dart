import 'package:flutter/services.dart';

/// Server scripts bundled from the repository's `server/` directory.
abstract final class RemoteScripts {
  static const String _assetDir = 'assets/server';

  /// Working directory on the server, relative to the SSH user's home.
  static const String workDir = 'kitsune';

  static const String setup = 'kitsune-setup.sh';
  static const String security = 'kitsune-security.sh';
  static const String authorizeKey = 'kitsune-authorize-key.sh';

  static Future<String> load(String name) => rootBundle.loadString('$_assetDir/$name');
}
