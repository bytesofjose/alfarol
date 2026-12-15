import 'package:flutter_test/flutter_test.dart';
import 'package:alfarol/player/queue_math.dart';

int Function(int) scriptedRandom(List<int> values) {
  var calls = 0;
  return (bound) {
    final value = values[calls++];
    expect(value, inInclusiveRange(0, bound - 1));
    return value;
  };
}

int neverRandom(int bound) =>
    throw StateError('randomBelow must not be called on this path');

int? nextIndex({
  required int length,
  required int current,
  required int repeatMode,
  bool auto = false,
  bool shuffle = false,
  int Function(int) randomBelow = neverRandom,
}) =>
    nextIndexFor(
      length: length,
      current: current,
      repeatMode: repeatMode,
      auto: auto,
      shuffle: shuffle,
      randomBelow: randomBelow,
    );

void main() {
  group('nextIndexFor sequential', () {
    test('repeat off advances mid-queue', () {
      expect(nextIndex(length: 3, current: 0, repeatMode: 0), 1);
      expect(nextIndex(length: 3, current: 1, repeatMode: 0), 2);
    });

    test('repeat off stops at end of queue', () {
      expect(nextIndex(length: 3, current: 2, repeatMode: 0, auto: true), isNull);
      expect(nextIndex(length: 3, current: 2, repeatMode: 0), isNull);
    });

    test('repeat all wraps at end of queue', () {
      expect(nextIndex(length: 3, current: 2, repeatMode: 1, auto: true), 0);
      expect(nextIndex(length: 3, current: 2, repeatMode: 1), 0);
    });

    test('repeat all advances mid-queue', () {
      expect(nextIndex(length: 3, current: 0, repeatMode: 1), 1);
    });

    test('repeat one manual skip advances mid-queue', () {
      expect(nextIndex(length: 3, current: 0, repeatMode: 2), 1);
      expect(nextIndex(length: 3, current: 1, repeatMode: 2), 2);
    });

    test('repeat one stops at end in the resolver, replay is separate', () {
      expect(nextIndex(length: 3, current: 2, repeatMode: 2, auto: true), isNull);
    });

    test('unknown repeat mode behaves as off at end', () {
      expect(nextIndex(length: 3, current: 2, repeatMode: 99, auto: true), isNull);
      expect(nextIndex(length: 3, current: 2, repeatMode: -1, auto: true), isNull);
    });
  });

  group('nextIndexFor empty and single-song queues', () {
    test('empty queue never advances', () {
      expect(nextIndex(length: 0, current: 0, repeatMode: 0, auto: true), isNull);
      expect(nextIndex(length: 0, current: 0, repeatMode: 1, auto: true), isNull);
      expect(nextIndex(length: 0, current: 0, repeatMode: 2, auto: true), isNull);
    });

    test('single song auto-advances only under repeat all', () {
      expect(nextIndex(length: 1, current: 0, repeatMode: 1, auto: true), 0);
    });

    test('single song manual next is a no-op under repeat all', () {
      expect(nextIndex(length: 1, current: 0, repeatMode: 1), isNull);
    });

    test('single song is a no-op under repeat off and repeat one resolver', () {
      expect(nextIndex(length: 1, current: 0, repeatMode: 0, auto: true), isNull);
      expect(nextIndex(length: 1, current: 0, repeatMode: 2, auto: true), isNull);
    });
  });

  group('nextIndexFor shuffle', () {
    test('shuffle never returns the current index', () {
      expect(
        nextIndex(
          length: 3,
          current: 1,
          repeatMode: 0,
          shuffle: true,
          randomBelow: scriptedRandom([1, 2]),
        ),
        2,
      );
      expect(
        nextIndex(
          length: 3,
          current: 1,
          repeatMode: 0,
          shuffle: true,
          randomBelow: scriptedRandom([1, 1, 0]),
        ),
        0,
      );
    });

    test('shuffle at last index can pick the first index', () {
      expect(
        nextIndex(
          length: 3,
          current: 2,
          repeatMode: 0,
          shuffle: true,
          randomBelow: scriptedRandom([0]),
        ),
        0,
      );
    });

    test('shuffle wins over repeat mode', () {
      expect(
        nextIndex(
          length: 4,
          current: 3,
          repeatMode: 1,
          shuffle: true,
          randomBelow: scriptedRandom([1]),
        ),
        1,
      );
    });
  });

  group('replayCurrentOnEnd', () {
    test('repeat one replays outside radio', () {
      expect(replayCurrentOnEnd(repeatMode: 2, isRadio: false), isTrue);
    });

    test('repeat one does not replay in radio', () {
      expect(replayCurrentOnEnd(repeatMode: 2, isRadio: true), isFalse);
    });

    test('repeat off and all never replay current on end', () {
      expect(replayCurrentOnEnd(repeatMode: 0, isRadio: false), isFalse);
      expect(replayCurrentOnEnd(repeatMode: 1, isRadio: false), isFalse);
    });
  });
}
