import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../api/subsonic_api.dart';

class ServerProfile {
  ServerProfile({
    required this.id,
    required this.name,
    required this.baseUrl,
    required this.username,
    this.password,
  });

  final String id;
  String name;
  String baseUrl;
  String username;
  String? password;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'baseUrl': baseUrl,
        'username': username,
        'password': password,
      };

  static ServerProfile fromJson(Map<String, dynamic> j) => ServerProfile(
        id: '${j['id']}',
        name: '${j['name'] ?? j['id']}',
        baseUrl: '${j['baseUrl'] ?? ''}',
        username: '${j['username'] ?? ''}',
        password: j['password'] as String?,
      );
}

class ServerStore extends ChangeNotifier {
  ServerStore();

  static const _kServers = 'alfarol.servers';
  static const _kCurrent = 'alfarol.currentServer';

  List<ServerProfile> servers = [];
  String? currentId;

  ServerProfile? get current {
    for (final s in servers) {
      if (s.id == currentId) return s;
    }
    return servers.isEmpty ? null : servers.first;
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kServers);
    if (raw != null) {
      try {
        final list = jsonDecode(raw) as List;
        servers = list
            .map((e) => ServerProfile.fromJson((e as Map).cast<String, dynamic>()))
            .toList();
      } catch (_) {}
    }
    currentId = prefs.getString(_kCurrent);
    if (currentId != null && servers.every((s) => s.id != currentId)) {
      currentId = null;
    }
    notifyListeners();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        _kServers, jsonEncode(servers.map((s) => s.toJson()).toList()));
    if (currentId != null) await prefs.setString(_kCurrent, currentId!);
    notifyListeners();
  }

  Future<void> add(ServerProfile p) async {
    servers.add(p);
    currentId ??= p.id;
    await _save();
  }

  Future<void> update(ServerProfile p) async {
    final i = servers.indexWhere((s) => s.id == p.id);
    if (i >= 0) servers[i] = p;
    await _save();
  }

  Future<void> remove(String id) async {
    servers.removeWhere((s) => s.id == id);
    if (currentId == id) currentId = servers.isEmpty ? null : servers.first.id;
    await _save();
  }

  Future<void> select(String id) async {
    currentId = id;
    await _save();
  }

  Future<SubsonicApi?> connectCurrent() async {
    final s = current;
    if (s == null || (s.password ?? '').isEmpty) return null;
    final api = SubsonicApi(
        baseUrl: s.baseUrl, username: s.username, password: s.password!);
    return await api.ping() ? api : null;
  }
}
