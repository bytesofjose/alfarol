import 'package:flutter_test/flutter_test.dart';
import 'package:alfarol/api/subsonic_api.dart';
import 'package:alfarol/ui/lyrics.dart';

Map<String, dynamic> entry(bool synced, List<Map<String, dynamic>> lines,
        {int? offset}) =>
    {
      'synced': synced,
      'line': lines,
      if (offset != null) 'offset': offset,
    };

void main() {
  group('syncedServerLines', () {
    test('reads start times from a synced entry', () {
      final lines = syncedServerLines({
        'structuredLyrics': [
          entry(true, [
            {'start': 2000, 'value': 'Line A'},
            {'start': 8000, 'value': 'Line B'},
          ]),
        ],
      });
      expect(lines.map((l) => l.text), ['Line A', 'Line B']);
      expect(lines.map((l) => l.at), [
        const Duration(seconds: 2),
        const Duration(seconds: 8),
      ]);
    });

    test('empty when the server only has unsynced lyrics', () {
      expect(
          syncedServerLines({
            'structuredLyrics': [
              entry(false, [
                {'value': 'Line A'},
              ]),
            ],
          }),
          isEmpty);
      expect(syncedServerLines({'lyrics': 'plain text'}), isEmpty);
      expect(syncedServerLines({}), isEmpty);
    });

    test('picks the synced entry when an unsynced one comes first', () {
      final lines = syncedServerLines({
        'structuredLyrics': [
          entry(false, [
            {'value': 'plain'},
          ]),
          entry(true, [
            {'start': 1000, 'value': 'timed'},
          ]),
        ],
      });
      expect(lines.single.text, 'timed');
    });

    test('applies offset, sorts, skips blank and untimed lines', () {
      final lines = syncedServerLines({
        'structuredLyrics': [
          entry(true, [
            {'start': 9000, 'value': 'late'},
            {'start': 500, 'value': 'early'},
            {'start': 4000, 'value': '  '},
            {'value': 'no start'},
          ], offset: 1000),
        ],
      });
      expect(lines.map((l) => l.text), ['early', 'late']);
      expect(lines.map((l) => l.at), [
        Duration.zero,
        const Duration(seconds: 8),
      ]);
    });
  });

  group('lyricsListText', () {
    test('joins the first structured entry without timestamps', () {
      expect(
          lyricsListText({
            'structuredLyrics': [
              entry(true, [
                {'start': 0, 'value': 'one'},
                {'start': 10, 'value': 'two'},
              ]),
            ],
          }),
          'one\ntwo');
    });

    test('falls back to plain lyrics, then empty', () {
      expect(lyricsListText({'lyrics': 'plain'}), 'plain');
      expect(lyricsListText({}), '');
    });
  });
}
