import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

const localAudioExts = {'mp3', 'flac', 'ogg', 'opus', 'm4a', 'wav', 'aac'};

class LocalStore extends ChangeNotifier {
  LocalStore();

  static const _kFolders = 'alfarol.localFolders';

  List<String> folders = [];
  List<Map<String, dynamic>> songs = [];
  bool scanning = false;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    folders = (prefs.getStringList(_kFolders) ?? []).toList();
    await rescan();
  }

  Future<void> addFolder(String path) async {
    var p = path.trim();
    if (p.startsWith('~')) {
      p = (Platform.environment['HOME'] ?? '') + p.substring(1);
    }
    final dir = Directory(p);
    if (!await dir.exists()) throw StateError('Folder does not exist');
    if (!folders.contains(p)) folders.add(p);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kFolders, folders);
    await rescan();
  }

  Future<void> removeFolder(String path) async {
    folders.remove(path);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kFolders, folders);
    await rescan();
  }

  Future<void> rescan() async {
    scanning = true;
    notifyListeners();
    final out = <Map<String, dynamic>>[];
    for (final root in folders) {
      try {
        await for (final e in Directory(root).list(recursive: true, followLinks: false)) {
          if (e is! File) continue;
          final name = e.path.split('/').last;
          final dot = name.lastIndexOf('.');
          if (dot < 0) continue;
          final ext = name.substring(dot + 1).toLowerCase();
          if (!localAudioExts.contains(ext)) continue;
          final base = name.substring(0, dot);
          String artist = '';
          String title = base;
          final sep = base.indexOf(' - ');
          if (sep > 0) {
            artist = base.substring(0, sep).trim();
            title = base.substring(sep + 3).trim();
          }
          final parts = e.path.split('/');
          final album = parts.length > 2 ? parts[parts.length - 2] : '';
          out.add({
            'id': 'local:${e.path}',
            'title': title,
            'artist': artist,
            'album': album,
            'suffix': ext,
            'path': e.path,
            'duration': 0,
            'local': true,
          });
        }
      } catch (_) {}
    }
    out.sort((a, b) => '${a['artist']} ${a['title']}'.compareTo('${b['artist']} ${b['title']}'));
    songs = out;
    scanning = false;
    notifyListeners();
  }

  bool get hasLibrary => folders.isNotEmpty;
}
