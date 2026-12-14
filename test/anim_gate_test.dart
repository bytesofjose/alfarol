import 'package:flutter_test/flutter_test.dart';
import 'package:alfarol/ui/anim_gate.dart';

void main() {
  group('shouldAnimateBadge', () {
    test('static badge never animates', () {
      expect(
        shouldAnimateBadge(animated: false, shimmerEnabled: true, playing: true),
        isFalse,
      );
    });

    test('shimmer disabled never animates', () {
      expect(
        shouldAnimateBadge(animated: true, shimmerEnabled: false, playing: true),
        isFalse,
      );
    });

    test('paused never animates', () {
      expect(
        shouldAnimateBadge(animated: true, shimmerEnabled: true, playing: false),
        isFalse,
      );
    });

    test('idle/stopped never animates', () {
      expect(
        shouldAnimateBadge(animated: true, shimmerEnabled: true, playing: false),
        isFalse,
      );
    });

    test('animates only when animated, enabled and playing', () {
      expect(
        shouldAnimateBadge(animated: true, shimmerEnabled: true, playing: true),
        isTrue,
      );
    });
  });

  group('shouldAnimateVisual', () {
    test('playing animates', () {
      expect(shouldAnimateVisual(playing: true), isTrue);
    });

    test('paused does not animate', () {
      expect(shouldAnimateVisual(playing: false), isFalse);
    });
  });

  group('shouldAnimateMarquee', () {
    test('playing animates', () {
      expect(shouldAnimateMarquee(playing: true), isTrue);
    });

    test('paused does not animate', () {
      expect(shouldAnimateMarquee(playing: false), isFalse);
    });
  });
}
