import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/server.dart';

/// Persists servers, including their private keys, in encrypted storage.
class ServerRepository {
  ServerRepository({FlutterSecureStorage? storage}) : _storage = storage ?? const FlutterSecureStorage();

  static const String _key = 'servers.v1';

  final FlutterSecureStorage _storage;

  Future<List<Server>> load() async {
    final raw = await _storage.read(key: _key);
    if (raw == null || raw.isEmpty) return [];
    final decoded = jsonDecode(raw);
    if (decoded is! List<Object?>) return [];
    return decoded.whereType<Map<String, Object?>>().map(Server.fromJson).toList();
  }

  Future<void> save(List<Server> servers) =>
      _storage.write(key: _key, value: jsonEncode([for (final s in servers) s.toJson()]));
}
