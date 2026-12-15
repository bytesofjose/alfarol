import 'package:flutter_test/flutter_test.dart';
import 'package:alfarol/ui/anim_gate.dart';

void main() {
  group('marqueeSample', () {
    test('null cap returns the full text', () {
      expect(marqueeSample('Now Playing Title', null), 'Now Playing Title');
    });

    test('zero cap returns the full text', () {
      expect(marqueeSample('Now Playing Title', 0), 'Now Playing Title');
    });

    test('negative cap returns the full text', () {
      expect(marqueeSample('Now Playing Title', -3), 'Now Playing Title');
    });

    test('positive cap takes that many characters', () {
      expect(marqueeSample('Now Playing Title', 3), 'Now');
      expect(marqueeSample('Now Playing Title', 5), 'Now P');
    });

    test('cap longer than the text returns the full text', () {
      expect(marqueeSample('Short', 99), 'Short');
    });

    test('cap equal to the length returns the full text', () {
      expect(marqueeSample('Equal', 5), 'Equal');
    });

    test('empty text stays empty for any cap', () {
      expect(marqueeSample('', 5), '');
      expect(marqueeSample('', null), '');
      expect(marqueeSample('', 0), '');
    });

    test('whitespace is preserved in the slice', () {
      expect(marqueeSample('  ab', 3), '  a');
    });

    test('slice never splits a combining grapheme', () {
      expect(marqueeSample('éxyz', 1), 'é');
      expect(marqueeSample('éxyz', 2), 'éx');
    });

    test('slice never splits a ZWJ emoji grapheme', () {
      expect(marqueeSample('a👨‍👩‍👧b', 1), 'a');
      expect(marqueeSample('a👨‍👩‍👧b', 2), 'a👨‍👩‍👧');
      expect(marqueeSample('a👨‍👩‍👧b', 3), 'a👨‍👩‍👧b');
    });
  });
}
