import 'dart:io';

/// Downloads fresh geoip.dat and geosite.dat files, the lists behind Smart mode and ad blocking.
class GeodataUpdater {
  const GeodataUpdater();

  static const String _base = 'https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download';
  static const List<String> _files = ['geoip.dat', 'geosite.dat'];

  /// Anything smaller is an error page rather than a list.
  static const int _minimumBytes = 100 * 1024;

  /// Replaces the files in [directory]; if any download fails, all the old files stay.
  Future<void> update(String directory) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    final downloaded = <File>[];
    try {
      for (final name in _files) {
        final file = File('$directory/$name.new');
        downloaded.add(file);
        final response = await (await client.getUrl(Uri.parse('$_base/$name'))).close();
        if (response.statusCode != HttpStatus.ok) throw HttpException('HTTP ${response.statusCode}');
        await response.pipe(file.openWrite()).timeout(const Duration(minutes: 5));
        if (await file.length() < _minimumBytes) throw const HttpException('The file is incomplete');
      }
      for (final file in downloaded) {
        await file.rename(file.path.substring(0, file.path.length - '.new'.length));
      }
    } finally {
      client.close(force: true);
      for (final file in downloaded) {
        if (file.existsSync()) await file.delete();
      }
    }
  }
}
