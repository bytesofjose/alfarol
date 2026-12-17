import 'package:flutter_test/flutter_test.dart';
import 'package:alfarol/ui/volume_hint.dart';

void main() {
  group('fmtVolumePercent', () {
    test('zero and full scale', () {
      expect(fmtVolumePercent(0), '0%');
      expect(fmtVolumePercent(1), '100%');
    });

    test('rounds to the nearest integer percent', () {
      expect(fmtVolumePercent(0.424), '42%');
      expect(fmtVolumePercent(0.426), '43%');
      expect(fmtVolumePercent(0.5), '50%');
      expect(fmtVolumePercent(0.07), '7%');
      expect(fmtVolumePercent(0.999), '100%');
      expect(fmtVolumePercent(0.004), '0%');
      expect(fmtVolumePercent(0.006), '1%');
    });

    test('clamps outside 0..1', () {
      expect(fmtVolumePercent(1.2), '100%');
      expect(fmtVolumePercent(-0.3), '0%');
    });
  });

  group('shouldShowVolumeHint', () {
    test('hidden when neither dragging nor hovering', () {
      expect(shouldShowVolumeHint(dragging: false, hovering: false), isFalse);
    });

    test('shown while hovering', () {
      expect(shouldShowVolumeHint(dragging: false, hovering: true), isTrue);
    });

    test('shown while dragging', () {
      expect(shouldShowVolumeHint(dragging: true, hovering: false), isTrue);
      expect(shouldShowVolumeHint(dragging: true, hovering: true), isTrue);
    });
  });

  group('volumePercentChanged', () {
    test('same rounded percent does not re-apply', () {
      expect(volumePercentChanged(0.42, 0.424), isFalse);
      expect(volumePercentChanged(0.0, 0.004), isFalse);
      expect(volumePercentChanged(0.987, 0.994), isFalse);
      expect(volumePercentChanged(1.0, 1.5), isFalse);
    });

    test('crossing a percent boundary re-applies', () {
      expect(volumePercentChanged(0.42, 0.426), isTrue);
      expect(volumePercentChanged(0.0, 0.006), isTrue);
      expect(volumePercentChanged(0.5, 0.0), isTrue);
    });
  });
}
