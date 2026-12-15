import 'package:characters/characters.dart';

String marqueeSample(String text, int? maxChars) {
  if (maxChars == null || maxChars <= 0 || text.isEmpty) return text;
  return text.characters.take(maxChars).toString();
}

bool shouldAnimateBadge({
  required bool animated,
  required bool shimmerEnabled,
  required bool playing,
}) =>
    animated && shimmerEnabled && playing;

bool shouldAnimateVisual({required bool playing}) => playing;

bool shouldAnimateMarquee({required bool playing}) => playing;
