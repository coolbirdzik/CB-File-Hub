/// Latch a decoded position event during a held seek. Polling only the latest
/// position can miss a successful rewind because playback continues from it.
class HeldSeekObservation {
  HeldSeekObservation({
    required this.origin,
    required this.forward,
    required this.paused,
    this.minimumMovement = const Duration(seconds: 8),
  });

  final Duration origin;
  final bool forward;
  final bool paused;
  final Duration minimumMovement;
  Duration? observedPosition;

  bool get observed => observedPosition != null;

  void observe(
    Duration position, {
    required bool playing,
    required bool completed,
    required Duration elapsed,
  }) {
    if (observed || completed || playing == paused) return;
    final movement = forward ? position - origin : origin - position;
    if (movement <= minimumMovement) return;
    // Natural forward playback must not satisfy the seek assertion.
    if (forward &&
        !paused &&
        movement <= elapsed + const Duration(seconds: 2)) {
      return;
    }
    observedPosition = position;
  }
}

/// Observe sustained playback after release, even if the next rendered frame
/// arrives after the clip has reached EOF. A final seek jump alone is not
/// evidence that playback resumed.
class ResumedPlaybackObservation {
  ResumedPlaybackObservation({
    this.minimumProgress = const Duration(milliseconds: 300),
  });

  final Duration minimumProgress;
  Duration? _lastPosition;
  Duration? _lastElapsed;
  Duration progress = Duration.zero;
  int _advances = 0;
  Duration? observedPosition;

  bool get observed => observedPosition != null;

  void observe(
    Duration position, {
    required bool playing,
    required bool completed,
    required Duration elapsed,
  }) {
    if (observed) return;
    if (!playing || completed) {
      _lastPosition = null;
      _lastElapsed = null;
      progress = Duration.zero;
      _advances = 0;
      return;
    }
    final previous = _lastPosition;
    final previousElapsed = _lastElapsed;
    _lastPosition = position;
    _lastElapsed = elapsed;
    if (previous == null || previousElapsed == null) return;
    final delta = position - previous;
    if (delta == Duration.zero) return;
    // An exact seek can land after key-up. Treat a discontinuity as a new
    // baseline; do not count the jump as normal forward playback.
    if (delta < Duration.zero ||
        delta > elapsed - previousElapsed + const Duration(milliseconds: 500)) {
      progress = Duration.zero;
      _advances = 0;
      return;
    }
    progress += delta;
    _advances++;
    if (progress >= minimumProgress && _advances >= 2) {
      observedPosition = position;
    }
  }
}
