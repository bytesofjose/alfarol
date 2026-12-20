import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

String subsonicToken(String password, String salt) =>
    md5.convert(utf8.encode(password + salt)).toString();

/// Plain text of an OpenSubsonic `lyricsList` (first entry, no timestamps).
String lyricsListText(Map<String, dynamic> ll) {
  final structured = ll['structuredLyrics'];
  if (structured is List && structured.isNotEmpty) {
    final lines = ((structured.first as Map)['line'] as List?) ?? [];
    return lines.map((l) => '${(l as Map)['value'] ?? ''}').join('\n');
  }
  if (ll['lyrics'] != null) return '${ll['lyrics']}';
  return '';
}

class SubsonicApi {
  SubsonicApi({
    required this.baseUrl,
    required this.username,
    required this.password,
    this.clientName = 'alfarol',
  });

  final String baseUrl;
  final String username;
  final String password;
  final String clientName;

  static const apiVersion = '1.16.1';
  static const format = 'json';

  Map<String, String> _authParams(String salt) {
    final token = subsonicToken(password, salt);
    return {
      'u': username,
      't': token,
      's': salt,
      'v': apiVersion,
      'c': clientName,
      'f': format,
    };
  }

  Uri _uri(String endpoint, [Map<String, String> extra = const {}]) {
    final salt = DateTime.now().millisecondsSinceEpoch.toRadixString(16);
    final params = {..._authParams(salt), ...extra};
    final base = baseUrl.endsWith('/') ? baseUrl : '$baseUrl/';
    return Uri.parse('${base}rest/$endpoint').replace(queryParameters: params);
  }

  /// Stable-salt URI for embeddable resources (cover art). Subsonic auth
  /// accepts any salt as long as token matches, so a fixed salt keeps the
  /// URL identical across builds — required for Flutter's ImageCache to hit.
  /// (Per-build timestamps here caused every cover to refetch on each
  /// rebuild, flashing the whole UI on play/pause/seek.)
  Uri _stableUri(String endpoint, [Map<String, String> extra = const {}]) {
    const salt = 'alfarol-cover';
    final params = {..._authParams(salt), ...extra};
    final base = baseUrl.endsWith('/') ? baseUrl : '$baseUrl/';
    return Uri.parse('${base}rest/$endpoint').replace(queryParameters: params);
  }

  Future<Map<String, dynamic>> _get(String endpoint, [Map<String, String> extra = const {}]) async {
    final res = await http.get(_uri(endpoint, extra)).timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) throw StateError('HTTP ${res.statusCode}');
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final sub = body['subsonic-response'] as Map<String, dynamic>;
    if (sub['status'] != 'ok') throw StateError(sub['error']?['message'] ?? 'API error');
    return sub;
  }

  Future<bool> ping() async {
    try {
      final sub = await _get('ping.view');
      return sub['status'] == 'ok';
    } catch (_) {
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> getAlbumList({String type = 'recent', int size = 50}) async {
    final sub = await _get('getAlbumList2.view', {'type': type, 'size': '$size'});
    final list = (sub['albumList2']?['album'] as List?) ?? [];
    return list.cast<Map<String, dynamic>>();
  }

  Future<List<Map<String, dynamic>>> getAlbumSongs(String albumId) async {
    final sub = await _get('getAlbum.view', {'id': albumId});
    final songs = (sub['album']?['song'] as List?) ?? [];
    return songs.cast<Map<String, dynamic>>();
  }

  /// Whole library: all albums (paginated server-side) + their songs in
  /// parallel. Cached by callers — do not call per rebuild.
  Future<List<Map<String, dynamic>>> getAllSongs({int albumLimit = 5000}) async {
    final out = <Map<String, dynamic>>[];
    var offset = 0;
    const page = 500;
    while (offset < albumLimit) {
      final sub = await _get('getAlbumList2.view',
          {'type': 'alphabeticalByName', 'size': '$page', 'offset': '$offset'});
      final albums =
          (sub['albumList2']?['album'] as List?) ?? [];
      if (albums.isEmpty) break;
      final lists = await Future.wait(albums.cast<Map<String, dynamic>>().map((a) async {
        try {
          return await getAlbumSongs('${a['id'] ?? ''}');
        } catch (_) {
          return <Map<String, dynamic>>[];
        }
      }));
      for (final l in lists) {
        out.addAll(l);
      }
      if (albums.length < page) break;
      offset += page;
    }
    return out;
  }

  Future<List<Map<String, dynamic>>> getArtists() async {
    final sub = await _get('getArtists.view');
    final out = <Map<String, dynamic>>[];
    final indexes = (sub['artists']?['index'] as List?) ?? [];
    for (final idx in indexes) {
      final artists = ((idx as Map)['artist'] as List?) ?? [];
      out.addAll(artists.cast<Map<String, dynamic>>());
    }
    return out;
  }

  Future<List<Map<String, dynamic>>> getArtistAlbums(String artistId) async {
    final sub = await _get('getArtist.view', {'id': artistId});
    final albums = (sub['artist']?['album'] as List?) ?? [];
    return albums.cast<Map<String, dynamic>>();
  }

  Future<Map<String, List<Map<String, dynamic>>>> search(String query, {int count = 25}) async {    final sub = await _get('search3.view', {
      'query': query,
      'songCount': '$count',
      'albumCount': '$count',
      'artistCount': '$count',
    });
    final r = (sub['searchResult3'] as Map?) ?? {};
    List<Map<String, dynamic>> castList(String key) =>
        ((r[key] as List?) ?? []).cast<Map<String, dynamic>>();
    return {'songs': castList('song'), 'albums': castList('album'), 'artists': castList('artist')};
  }

  String streamUrl(String songId, {int? maxBitRate}) {
    final extra = <String, String>{'id': songId};
    if (maxBitRate != null) extra['maxBitRate'] = '$maxBitRate';
    return _uri('stream.view', extra).toString();
  }

  String coverUrl(String id, {int size = 300}) {
    return _stableUri('getCoverArt.view', {'id': id, 'size': '$size'}).toString();
  }

  Future<List<Map<String, dynamic>>> getPlaylists() async {
    final sub = await _get('getPlaylists.view');
    final list = (sub['playlists']?['playlist'] as List?) ?? [];
    return list.cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> getPlaylist(String id) async {
    final sub = await _get('getPlaylist.view', {'id': id});
    return (sub['playlist'] as Map?)?.cast<String, dynamic>() ?? {};
  }

  Future<String> createPlaylist(String name) async {
    final sub = await _get('createPlaylist.view', {'name': name});
    final pl = (sub['playlist'] as Map?) ?? {};
    return '${pl['id'] ?? ''}';
  }

  Future<void> updatePlaylist(String playlistId, {List<String>? songIdsToAdd, List<int>? songIndexesToRemove}) async {
    final extra = <String, String>{'playlistId': playlistId};
    if (songIdsToAdd != null) {
      for (var i = 0; i < songIdsToAdd.length; i++) {
        extra['songIdToAdd'] = songIdsToAdd[i];
        if (i < songIdsToAdd.length - 1) {
          await _get('updatePlaylist.view', Map.of(extra));
          extra.remove('songIdToAdd');
        }
      }
    }
    if (songIndexesToRemove != null) {
      for (var i = 0; i < songIndexesToRemove.length; i++) {
        extra['songIndexToRemove'] = '${songIndexesToRemove[i]}';
        if (i < songIndexesToRemove.length - 1) {
          await _get('updatePlaylist.view', Map.of(extra));
          extra.remove('songIndexToRemove');
        }
      }
    }
    await _get('updatePlaylist.view', extra);
  }

  Future<void> deletePlaylist(String id) async {
    await _get('deletePlaylist.view', {'id': id});
  }

  Future<Map<String, List<Map<String, dynamic>>>> getStarred() async {
    final sub = await _get('getStarred2.view');
    final s = (sub['starred2'] as Map?) ?? {};
    List<Map<String, dynamic>> castList(String key) =>
        ((s[key] as List?) ?? []).cast<Map<String, dynamic>>();
    return {'songs': castList('song'), 'albums': castList('album'), 'artists': castList('artist')};
  }

  Future<void> star(String id) => _get('star.view', {'id': id});
  Future<void> unstar(String id) => _get('unstar.view', {'id': id});
  Future<void> scrobble(String id, {bool submission = true}) =>
      _get('scrobble.view', {'id': id, 'submission': submission ? 'true' : 'false'});

  Future<List<Map<String, dynamic>>> getRandomSongs({int size = 25, String? genre, int? fromYear, int? toYear}) async {
    final extra = <String, String>{'size': '$size'};
    if (genre != null) extra['genre'] = genre;
    if (fromYear != null) extra['fromYear'] = '$fromYear';
    if (toYear != null) extra['toYear'] = '$toYear';
    final sub = await _get('getRandomSongs.view', extra);
    final list = (sub['randomSongs']?['song'] as List?) ?? [];
    return list.cast<Map<String, dynamic>>();
  }

  Future<List<Map<String, dynamic>>> getNewestSongs({int albumCount = 20}) async {
    final albums = await getAlbumList(type: 'newest', size: albumCount);
    final parts = await Future.wait(albums.map((a) async {
      try {
        return await getAlbumSongs(a['id'] as String);
      } catch (_) {
        return <Map<String, dynamic>>[];
      }
    }));
    return parts.expand((e) => e).toList();
  }

  Future<List<Map<String, dynamic>>> getRadioStations() async {
    final sub = await _get('getInternetRadioStations.view');
    final list = (sub['internetRadioStations']?['internetRadioStation'] as List?) ?? [];
    return list.cast<Map<String, dynamic>>();
  }

  Future<List<Map<String, dynamic>>> getSimilarSongs(String id,
      {int count = 50}) async {
    final sub =
        await _get('getSimilarSongs.view', {'id': id, 'count': '$count'});
    final list = (sub['similarSongs']?['song'] as List?) ?? [];
    return list.cast<Map<String, dynamic>>();
  }

  Future<List<Map<String, dynamic>>> getMusicFolders() async {
    final sub = await _get('getMusicFolders.view');
    final list = (sub['musicFolders']?['musicFolder'] as List?) ?? [];
    return list.cast<Map<String, dynamic>>();
  }

  Future<List<Map<String, dynamic>>> getIndexArtists({String? musicFolderId}) async {
    final extra = <String, String>{};
    if (musicFolderId != null) extra['musicFolderId'] = musicFolderId;
    final sub = await _get('getArtists.view', extra);
    final out = <Map<String, dynamic>>[];
    final indexes = (sub['artists']?['index'] as List?) ?? [];
    for (final idx in indexes) {
      final artists = ((idx as Map)['artist'] as List?) ?? [];
      out.addAll(artists.cast<Map<String, dynamic>>());
    }
    return out;
  }

  Future<List<Map<String, dynamic>>> getNowPlaying() async {
    final sub = await _get('getNowPlaying.view');
    final np = (sub['nowPlaying'] as Map?) ?? {};
    final list = (np['entry'] as List?) ?? [];
    return list.cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> getLyricsList(String songId) async {
    final sub = await _get('getLyricsBySongId.view', {'id': songId});
    final ll = sub['lyricsList'];
    return ll is Map ? ll.cast<String, dynamic>() : <String, dynamic>{};
  }

  Future<String> getLyrics(String songId) async =>
      lyricsListText(await getLyricsList(songId));

  Future<Map<String, dynamic>?> getUser(String targetUsername) async {
    try {
      final sub = await _get('getUser.view', {'username': targetUsername});
      final u = sub['user'];
      if (u is Map) return u.cast<String, dynamic>();
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<bool> isAdmin() async {
    final u = await getUser(username);
    if (u == null) return false;
    final v = u['adminRole'];
    if (v is bool) return v;
    if (v is String) return v.toLowerCase() == 'true';
    return false;
  }

  Future<bool> startScan({bool fullScan = false}) async {
    try {
      await _get('startScan.view', fullScan ? {'fullScan': 'true'} : {});
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> isScanning() async {
    try {
      final sub = await _get('getScanStatus.view');
      final st = sub['scanStatus'];
      if (st is Map) {
        final s = st['scanning'];
        if (s is bool) return s;
        if (s is String) return s.toLowerCase() == 'true';
      }
      return false;
    } catch (_) {
      return false;
    }
  }
}
