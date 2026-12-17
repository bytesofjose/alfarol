int _volumePercentInt(double v) => (v.clamp(0.0, 1.0) * 100).round();

String fmtVolumePercent(double v) => '${_volumePercentInt(v)}%';

bool shouldShowVolumeHint({required bool dragging, required bool hovering}) =>
    dragging || hovering;

bool volumePercentChanged(double applied, double next) =>
    _volumePercentInt(applied) != _volumePercentInt(next);
