import 'package:flutter_test/flutter_test.dart';
import 'package:alfarol/ui/player_bar_layout.dart';

void main() {
  group('playerBarCenterFraction', () {
    test('playbar constants center the controls at 0.5', () {
      expect(
        playerBarCenterFraction(
          left: playerBarLeftFlex,
          center: playerBarCenterFlex,
          right: playerBarRightFlex,
        ),
        0.5,
      );
    });

    test('balanced flex 5/4/5 centers at 0.5', () {
      expect(
        playerBarCenterFraction(left: 5, center: 4, right: 5),
        0.5,
      );
    });

    test('legacy flex 6/4/4 sits right of center at 4/7', () {
      expect(
        playerBarCenterFraction(left: 6, center: 4, right: 4),
        closeTo(4 / 7, 1e-9),
      );
    });

    test('equal flex 1/1/1 centers at 0.5', () {
      expect(
        playerBarCenterFraction(left: 1, center: 1, right: 1),
        0.5,
      );
    });

    test('asymmetric flex 2/3/5 lands at 0.35', () {
      expect(
        playerBarCenterFraction(left: 2, center: 3, right: 5),
        closeTo(0.35, 1e-9),
      );
    });
  });
}
