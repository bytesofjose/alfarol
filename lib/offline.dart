import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import '../api/subsonic_api.dart';

class OfflineStore extends ChangeNotifier {
  OfflineStore();

  Directory? dir;
  Map<String, Map<String, dynamic>> tracks = {};
  bool downloading = false;
  String? progressLabel;

  Future<void> init() async {
    final base = await getApplicationSupportDirectory();
    dir = Directory('${base.path}/offline');
    if (!await dir!.exists()) await dir!.create(recursive: true);
    await _loadIndex();
  }

  File _indexFile() => File('${dir!.path}/index.json');

  Future<void> _loadIndex() async {
    try {
      final f = _indexFile();
      if (!await f.exists()) return;
      final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      tracks = j.map((k, v) => MapEntry(k, (v as Map).cast<String, dynamic>()));
    } catch (_) {}
    notifyListeners();
  }

  Future<void> _saveIndex() async {
    try {
      await _indexFile().writeAsString(jsonEncode(tracks));
    } catch (_) {}
  }

  bool has(String id) => tracks.containsKey(id) && File('${dir!.path}/${tracks[id]!['file']}').existsSync();

  String? pathFor(String id) {
    if (!has(id)) return null;
    return '${dir!.path}/${tracks[id]!['file']}';
  }

  int get count => tracks.keys.where(has).length;

  Future<int> sizeBytes() async {
    var total = 0;
    for (final id in tracks.keys) {
      try {
        total += await File('${dir!.path}/${tracks[id]!['file']}').length();
      } catch (_) {}
    }
    return total;
  }

  Future<bool> downloadTrack(SubsonicApi api, Map<String, dynamic> song) async {
    final id = song['id'] as String;
    if (dir == null) await init();
    if (has(id)) return true;
    downloading = true;
    progressLabel = '${song['title'] ?? id}';
    notifyListeners();
    try {
      final url = api.streamUrl(id, maxBitRate: null).replaceAll('stream.view', 'download.view');
      final req = await HttpClient().getUrl(Uri.parse(url));
      final res = await req.close();
      if (res.statusCode != 200) throw StateError('HTTP ${res.statusCode}');
      final suffix = (song['suffix'] ?? 'mp3').toString();
      final file = File('${dir!.path}/$id.$suffix');
      final sink = file.openWrite();
      await res.pipe(sink);
      await sink.close();
      tracks[id] = {
        'file': '$id.$suffix',
        'title': song['title'],
        'artist': song['artist'],
        'album': song['album'],
        'duration': song['duration'],
        'suffix': suffix,
        'bitRate': song['bitRate'],
        'year': song['year'],
        'genre': song['genre'],
        'coverArt': song['coverArt'],
        'albumId': song['albumId'],
      };
      await _saveIndex();
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    } finally {
      downloading = false;
      progressLabel = null;
      notifyListeners();
    }
  }

  Future<void> remove(String id) async {
    try {
      if (tracks.containsKey(id)) {
        await File('${dir!.path}/${tracks[id]!['file']}').delete();
      }
    } catch (_) {}
    tracks.remove(id);
    await _saveIndex();
    notifyListeners();
  }

  List<Map<String, dynamic>> localSongs() => [
        for (final e in tracks.entries)
          if (has(e.key)) {'id': e.key, ...e.value},
      ];
}
