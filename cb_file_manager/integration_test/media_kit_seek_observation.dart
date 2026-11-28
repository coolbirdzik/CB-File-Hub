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
