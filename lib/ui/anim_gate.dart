bool shouldAnimateBadge({
  required bool animated,
  required bool shimmerEnabled,
  required bool playing,
}) =>
    animated && shimmerEnabled && playing;

bool shouldAnimateVisual({required bool playing}) => playing;

bool shouldAnimateMarquee({required bool playing}) => playing;
