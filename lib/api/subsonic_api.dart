import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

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
    final token = md5.convert(utf8.encode(password + salt)).toString();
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

  Future<Map<String, List<Map<String, dynamic>>>> search(String query, {int count = 25}) async {
    final sub = await _get('search3.view', {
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
    return _uri('getCoverArt.view', {'id': id, 'size': '$size'}).toString();
  }
}
