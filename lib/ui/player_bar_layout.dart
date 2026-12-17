const playerBarLeftFlex = 5;
const playerBarCenterFlex = 4;
const playerBarRightFlex = 5;

double playerBarCenterFraction({
  required int left,
  required int center,
  required int right,
}) {
  final total = left + center + right;
  return (left + center / 2) / total;
}
