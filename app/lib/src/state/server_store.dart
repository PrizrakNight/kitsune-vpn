import 'package:material_ui/material_ui.dart';

import '../models/server.dart';
import '../services/server_repository.dart';

/// App-wide list of servers backed by encrypted storage.
class ServerStore extends ChangeNotifier {
  ServerStore({ServerRepository? repository}) : _repository = repository ?? ServerRepository();

  final ServerRepository _repository;
  List<Server> _servers = const [];
  bool _loaded = false;
  bool _revealAddresses = false;

  List<Server> get servers => _servers;
  bool get isLoaded => _loaded;

  /// Whether full IP addresses are shown instead of masked ones.
  bool get revealAddresses => _revealAddresses;

  Server? byId(String id) {
    for (final server in _servers) {
      if (server.id == id) return server;
    }
    return null;
  }

  Future<void> load() async {
    _servers = await _repository.load();
    _loaded = true;
    notifyListeners();
  }

  /// Inserts [server] or replaces the stored server with the same id.
  Future<void> put(Server server) async {
    final index = _servers.indexWhere((s) => s.id == server.id);
    _servers = [
      for (final s in _servers) s.id == server.id ? server : s,
      if (index < 0) server,
    ];
    notifyListeners();
    await _repository.save(_servers);
  }

  Future<void> remove(String id) async {
    _servers = _servers.where((s) => s.id != id).toList();
    notifyListeners();
    await _repository.save(_servers);
  }

  void toggleAddresses() {
    _revealAddresses = !_revealAddresses;
    notifyListeners();
  }
}

/// Provides the [ServerStore] to the widget tree.
class StoreScope extends InheritedNotifier<ServerStore> {
  const StoreScope({super.key, required ServerStore store, required super.child}) : super(notifier: store);

  static ServerStore of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<StoreScope>()!.notifier!;

  /// Reads the store without subscribing to changes.
  static ServerStore read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<StoreScope>()!.notifier!;
}

/// Masks the middle octets of an IPv4 address unless [reveal] is set.
String maskAddress(String address, {required bool reveal}) {
  if (reveal) return address;
  final parts = address.split('.');
  if (parts.length != 4) return address;
  return '${parts[0]}.${parts[1]}.•••.${parts[3]}';
}
