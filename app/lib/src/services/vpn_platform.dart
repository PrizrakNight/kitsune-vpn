import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/vpn_status.dart';

/// An installed app that can use the network.
class InstalledApp {
  const InstalledApp({required this.package, required this.name, required this.system});

  final String package;
  final String name;
  final bool system;
}

/// Result of reading share links or configs.
class ImportResult {
  const ImportResult(this.profiles, this.skipped);

  /// Fields of each profile, see [VpnProfile.fields].
  final List<Map<String, Object?>> profiles;

  /// How many entries could not be read.
  final int skipped;
}

/// Error reported by the VPN core or by Android.
class VpnException implements Exception {
  const VpnException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Access to the VPN service, the core and related Android features.
class VpnPlatform {
  const VpnPlatform();

  static const MethodChannel _methods = MethodChannel('io.github.prizraknight.kitsune/vpn/methods');
  static const EventChannel _events = EventChannel('io.github.prizraknight.kitsune/vpn/events');

  /// Emits a [VpnStatus] on every change and about once a second while the VPN is on,
  /// and a [String] when the app is opened with a link or an action.
  Stream<Object> events() => _events.receiveBroadcastStream().map((event) {
    final map = event as Map<Object?, Object?>;
    final status = map['status'] as String?;
    return status == null ? map['opened']! : VpnStatus.fromJson(jsonDecode(status) as Map<String, Object?>);
  });

  Future<ImportResult> import(String text) async {
    final result = await _invoke('import', {'text': text});
    return ImportResult((result['profiles']! as List<Object?>).cast(), result['skipped']! as int);
  }

  Future<String> link(Map<String, Object?> profile) async =>
      (await _invoke('link', {'profile': profile}))['link']! as String;

  /// Throws a [VpnException] if the core cannot run [session].
  Future<void> check(Map<String, Object?> session) => _invoke('check', {'session': session});

  /// Returns the complete Xray config of a session.
  Future<String> config(Map<String, Object?> session) async => (await _invoke('config', session))['config']! as String;

  /// Measures the latency of [nodes] by their ids; -1 means no response.
  Future<Map<String, int>> measure(
    List<Map<String, Object?>> nodes, {
    bool tcp = false,
    List<String> urls = const [],
  }) async {
    final result = await _invoke('measure', {'nodes': nodes, 'tcp': tcp, 'urls': urls});
    return (result['latency']! as Map<String, Object?>).map((id, value) => MapEntry(id, value! as int));
  }

  Future<String> coreVersion() async => (await _invoke('version', const {}))['xray']! as String;

  Future<Map<String, Object?>> _invoke(String method, Map<String, Object?> arguments) async {
    final result = await _call<String>('invoke', {'method': method, 'arguments': jsonEncode(arguments)});
    return jsonDecode(result!) as Map<String, Object?>;
  }

  Future<String?> readSecret(String name) => _call('readSecret', {'name': name});
  Future<void> writeSecret(String name, String text) => _call<void>('writeSecret', {'name': name, 'text': text});

  /// Asks Android for the permission to run a VPN; returns whether it is granted.
  Future<bool> prepare() async => await _call<bool>('prepare') ?? false;

  Future<void> saveSession(Map<String, Object?> session) =>
      _call<void>('saveSession', {'session': jsonEncode(session)});
  Future<void> start() => _call<void>('start');
  Future<void> stop() => _call<void>('stop');

  /// Moves a running session to another of its profiles.
  Future<void> select(String id) => _call<void>('select', {'id': id});

  Future<String> logs() async => await _call<String>('logs') ?? '';

  /// Traffic per day and per profile: `{"2026-01-31": {"id": [down, up]}}`.
  Future<Map<String, Object?>> usage() async =>
      jsonDecode(await _call<String>('usage') ?? '{}') as Map<String, Object?>;
  Future<void> clearUsage() => _call<void>('clearUsage');

  Future<List<InstalledApp>> apps() async => [
    for (final app in (await _call<List<Object?>>('apps') ?? const []).cast<Map<Object?, Object?>>())
      InstalledApp(package: app['package']! as String, name: app['name']! as String, system: app['system']! as bool),
  ];
  Future<Uint8List?> appIcon(String package) => _call('appIcon', {'package': package});

  /// Each of these returns `null` if the user cancels.
  Future<String?> scanQr() => _call('scan');
  Future<String?> readQrImage() => _call('readImage');
  Future<String?> readFile() => _call('readFile');
  Future<bool> saveFile(String name, String text) async =>
      await _call<bool>('saveFile', {'name': name, 'text': text}) ?? false;

  /// Directory of the geoip.dat and geosite.dat files.
  Future<String> geodataPath() async => (await _call<String>('geodata'))!;

  Future<void> openVpnSettings() => _call<void>('openVpnSettings');
  Future<bool> isBatteryUnrestricted() async => await _call<bool>('isBatteryUnrestricted') ?? true;
  Future<void> openBatterySettings() => _call<void>('openBatterySettings');

  static Future<T?> _call<T>(String method, [Map<String, Object?>? arguments]) async {
    try {
      return await _methods.invokeMethod<T>(method, arguments);
    } on PlatformException catch (e) {
      throw VpnException(e.message ?? e.code);
    } on MissingPluginException {
      throw const VpnException('unavailable');
    }
  }
}
