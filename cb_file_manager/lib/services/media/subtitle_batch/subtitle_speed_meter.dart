/// Media time generated per wall-clock time over a recent [window]: 10 means
/// ten seconds of video per second, i.e. 10× real time.
///
/// Work arrives in chunk-sized steps (up to 29.2 s at once), so the rate is
/// taken from the oldest sample in the window to now. A stalled job decays to
/// zero instead of showing its last good rate.
class SubtitleSpeedMeter {
  final Duration window;

  /// No rate is shown before this much time has passed; model loading
  /// would otherwise dominate the first seconds.
  final Duration minimum;
  final DateTime Function() _now;
  final _samples = <({DateTime at, int total})>[];
  int _total = 0;

  SubtitleSpeedMeter({
    this.window = const Duration(minutes: 1),
    this.minimum = const Duration(seconds: 3),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  /// Starts measuring from now, keeping nothing older.
  void reset() {
    _samples
      ..clear()
      ..add((at: _now(), total: _total));
  }

  /// Records [mediaMs] of newly generated media.
  void add(int mediaMs) {
    if (mediaMs <= 0) return;
    if (_samples.isEmpty) reset();
    _total += mediaMs;
    _samples.add((at: _now(), total: _total));
    _trim(_now());
  }

  /// Media milliseconds per wall millisecond, or null until [minimum] passed.
  double? get speed {
    if (_samples.isEmpty) return null;
    final now = _now();
    _trim(now);
    final first = _samples.first;
    final elapsed = now.difference(first.at).inMilliseconds;
    if (elapsed < minimum.inMilliseconds) return null;
    return (_total - first.total) / elapsed;
  }

  void _trim(DateTime now) {
    final cutoff = now.subtract(window);
    // Keep the newest sample before the cutoff as the window's baseline.
    while (_samples.length > 1 && !_samples[1].at.isAfter(cutoff)) {
      _samples.removeAt(0);
    }
    final first = _samples.first;
    if (first.at.isBefore(cutoff)) {
      _samples[0] = (at: cutoff, total: first.total);
    }
  }
}

/// `12×`, `2.5×`, `0.48×`: few digits, enough to compare.
String formatSubtitleSpeed(double speed) {
  final digits = speed >= 10
      ? 0
      : speed >= 1
      ? 1
      : 2;
  return '${speed.toStringAsFixed(digits)}×';
}
