int? nextIndexFor({
  required int length,
  required int current,
  required int repeatMode,
  required bool auto,
  required bool shuffle,
  required int Function(int bound) randomBelow,
}) {
  if (length <= 0) return null;
  if (length == 1) {
    return (repeatMode == 1 && auto) ? 0 : null;
  }
  if (shuffle) {
    var n = current;
    while (n == current) {
      n = randomBelow(length);
    }
    return n;
  }
  final n = current + 1;
  if (n >= length) {
    return repeatMode == 1 ? 0 : null;
  }
  return n;
}

bool replayCurrentOnEnd({required int repeatMode, required bool isRadio}) =>
    repeatMode == 2 && !isRadio;
