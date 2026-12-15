import 'package:flutter_test/flutter_test.dart';
import 'package:alfarol/api/subsonic_api.dart';

void main() {
  group('subsonicToken', () {
    test('md5 of empty password and empty salt', () {
      expect(subsonicToken('', ''), 'd41d8cd98f00b204e9800998ecf8427e');
    });

    test('md5 of abc split as a+bc', () {
      expect(subsonicToken('a', 'bc'), '900150983cd24fb0d6963f7d28e17f72');
    });

    test('md5 of abc split as ab+c gives same token', () {
      expect(subsonicToken('ab', 'c'), '900150983cd24fb0d6963f7d28e17f72');
    });

    test('md5 of abc as empty password plus abc salt', () {
      expect(subsonicToken('', 'abc'), '900150983cd24fb0d6963f7d28e17f72');
    });

    test('concatenation order matters', () {
      expect(subsonicToken('bc', 'a'), isNot('900150983cd24fb0d6963f7d28e17f72'));
    });

    test('known sentence vector with empty salt', () {
      expect(
        subsonicToken('The quick brown fox jumps over the lazy dog', ''),
        '9e107d9d372bb6826bd81d3542a419d6',
      );
    });

    test('known sentence vector as salt with empty password', () {
      expect(
        subsonicToken('', 'The quick brown fox jumps over the lazy dog'),
        '9e107d9d372bb6826bd81d3542a419d6',
      );
    });

    test('unicode password yields a 32 char hex token', () {
      expect(subsonicToken('pässwörd', 'sält'), matches(RegExp(r'^[0-9a-f]{32}$')));
    });
  });
}
