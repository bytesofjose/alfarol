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

  Future<bool> ping() async {
    final res = await http.get(_uri('ping.view')).timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) return false;
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final sub = body['subsonic-response'] as Map<String, dynamic>;
    return sub['status'] == 'ok';
  }

  Future<List<Map<String, dynamic>>> getAlbumList({String type = 'recent', int size = 50}) async {
    final res = await http
        .get(_uri('getAlbumList2.view', {'type': type, 'size': '$size'}))
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) throw StateError('HTTP ${res.statusCode}');
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final sub = body['subsonic-response'] as Map<String, dynamic>;
    if (sub['status'] != 'ok') throw StateError(sub['error']?['message'] ?? 'API error');
    final list = (sub['albumList2']?['album'] as List?) ?? [];
    return list.cast<Map<String, dynamic>>();
  }

  Future<List<Map<String, dynamic>>> getAlbumSongs(String albumId) async {
    final res = await http
        .get(_uri('getAlbum.view', {'id': albumId}))
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) throw StateError('HTTP ${res.statusCode}');
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final sub = body['subsonic-response'] as Map<String, dynamic>;
    if (sub['status'] != 'ok') throw StateError(sub['error']?['message'] ?? 'API error');
    final songs = (sub['album']?['song'] as List?) ?? [];
    return songs.cast<Map<String, dynamic>>();
  }

  String streamUrl(String songId, {int? maxBitRate}) {
    final extra = <String, String>{'id': songId};
    if (maxBitRate != null) extra['maxBitRate'] = '$maxBitRate';
    return _uri('stream.view', extra).toString();
  }
}
