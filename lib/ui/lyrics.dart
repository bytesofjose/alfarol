import 'dart:convert';
import 'package:http/http.dart' as http;
import '../api/subsonic_api.dart';

class LyricLine {
  const LyricLine(this.at, this.text);

  final Duration at;
  final String text;
}

class LyricsData {
  const LyricsData(this.lines, this.synced);

  final List<LyricLine> lines;
  final bool synced;
}

final _lrcStamp = RegExp(r'\[(\d+):(\d+(?:\.\d+)?)\]');

List<LyricLine> _parseLrc(String raw) {
  final out = <LyricLine>[];
  for (final rawLine in raw.split('\n')) {
    final matches = _lrcStamp.allMatches(rawLine).toList();
    if (matches.isEmpty) continue;
    final text = rawLine.replaceAll(_lrcStamp, '').trim();
    if (text.isEmpty) continue;
    for (final m in matches) {
      final min = int.parse(m.group(1)!);
      final sec = double.parse(m.group(2)!);
      out.add(LyricLine(
          Duration(milliseconds: (min * 60000 + sec * 1000).toInt()), text));
    }
  }
  out.sort((a, b) => a.at.compareTo(b.at));
  return out;
}

/// Timed lines of the first synced entry in an OpenSubsonic `lyricsList`
/// (`line[].start` in ms, minus the entry `offset`), or [] when the server
/// only has unsynced lyrics.
List<LyricLine> syncedServerLines(Map<String, dynamic> lyricsList) {
  final structured = lyricsList['structuredLyrics'];
  if (structured is! List) return const [];
  for (final entry in structured) {
    if (entry is! Map || entry['synced'] != true) continue;
    final off = entry['offset'];
    final offset = off is num ? off.toInt() : 0;
    final out = <LyricLine>[];
    for (final l in (entry['line'] as List?) ?? const []) {
      if (l is! Map || l['start'] is! num) continue;
      final text = '${l['value'] ?? ''}'.trim();
      if (text.isEmpty) continue;
      final ms = (l['start'] as num).toInt() - offset;
      out.add(LyricLine(Duration(milliseconds: ms < 0 ? 0 : ms), text));
    }
    if (out.isEmpty) continue;
    out.sort((a, b) => a.at.compareTo(b.at));
    return out;
  }
  return const [];
}

Future<LyricsData> fetchLyrics(
    SubsonicApi api, Map<String, dynamic> song) async {
  try {
    final list = await api.getLyricsList(song['id'] as String);
    final synced = syncedServerLines(list);
    if (synced.isNotEmpty) return LyricsData(synced, true);
    final plain = lyricsListText(list);
    final lines = plain
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .map((l) => LyricLine(Duration.zero, l))
        .toList();
    if (lines.isNotEmpty) return LyricsData(lines, false);
  } catch (_) {}
  try {
    final dur = ((song['duration'] ?? 0) as num).toInt();
    final uri = Uri.https('lrclib.net', '/api/get', {
      'artist_name': '${song['artist'] ?? ''}',
      'track_name': '${song['title'] ?? ''}',
      'album_name': '${song['album'] ?? ''}',
      'duration': '$dur',
    });
    final resp = await http.get(uri,
        headers: {'User-Agent': 'Alfarol (https://github.com/alfarol)'}).timeout(
        const Duration(seconds: 10));
    if (resp.statusCode == 200) {
      final j = json.decode(resp.body) as Map<String, dynamic>;
      final synced = _parseLrc('${j['syncedLyrics'] ?? ''}');
      if (synced.isNotEmpty) return LyricsData(synced, true);
      final lines = ('${j['plainLyrics'] ?? ''}')
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .map((l) => LyricLine(Duration.zero, l))
          .toList();
      if (lines.isNotEmpty) return LyricsData(lines, false);
    }
  } catch (_) {}
  return const LyricsData([], false);
}
