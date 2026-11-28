import 'package:flutter_test/flutter_test.dart';

import '../../integration_test/media_kit_seek_observation.dart';

void main() {
  test(
    'latches an actual rewind even if playback later leaves the preview',
    () {
      final observation = HeldSeekObservation(
        origin: const Duration(seconds: 20),
        forward: false,
        paused: false,
      );
      observation.observe(
        const Duration(seconds: 11),
        playing: true,
        completed: false,
        elapsed: const Duration(seconds: 1),
      );
      observation.observe(
        const Duration(seconds: 17),
        playing: true,
        completed: false,
        elapsed: const Duration(seconds: 7),
      );
      expect(observation.observedPosition, const Duration(seconds: 11));
    },
  );

  test('natural forward playback does not count as a held seek', () {
    final observation = HeldSeekObservation(
      origin: const Duration(seconds: 9),
      forward: true,
      paused: false,
    );
    observation.observe(
      const Duration(seconds: 18),
      playing: true,
      completed: false,
      elapsed: const Duration(seconds: 9),
    );
    expect(observation.observed, isFalse);
    observation.observe(
      const Duration(seconds: 22),
      playing: true,
      completed: false,
      elapsed: const Duration(seconds: 10),
    );
    expect(observation.observed, isTrue);
  });

  test('ignores the wrong playback state and EOF during a paused seek', () {
    final observation = HeldSeekObservation(
      origin: const Duration(seconds: 20),
      forward: false,
      paused: true,
    );
    observation.observe(
      const Duration(seconds: 10),
      playing: true,
      completed: false,
      elapsed: Duration.zero,
    );
    observation.observe(
      const Duration(seconds: 9),
      playing: false,
      completed: true,
      elapsed: Duration.zero,
    );
    expect(observation.observed, isFalse);
    observation.observe(
      const Duration(seconds: 10),
      playing: false,
      completed: false,
      elapsed: Duration.zero,
    );
    expect(observation.observed, isTrue);
  });

  test('latches resumed playback before EOF even if the UI samples later', () {
    final observation = ResumedPlaybackObservation();
    for (final (position, elapsed) in [
      (29900, 0),
      (30050, 150),
      (30250, 350),
    ]) {
      observation.observe(
        Duration(milliseconds: position),
        playing: true,
        completed: false,
        elapsed: Duration(milliseconds: elapsed),
      );
    }
    expect(observation.observedPosition, const Duration(milliseconds: 30250));
    observation.observe(
      const Duration(milliseconds: 30528),
      playing: false,
      completed: true,
      elapsed: const Duration(seconds: 1),
    );
    expect(observation.observed, isTrue);
  });

  test('a final seek jump alone does not prove resumed playback', () {
    final observation = ResumedPlaybackObservation();
    void position(int milliseconds, int elapsed, {bool playing = true}) =>
        observation.observe(
          Duration(milliseconds: milliseconds),
          playing: playing,
          completed: false,
          elapsed: Duration(milliseconds: elapsed),
        );
    position(9000, 0);
    position(21000, 50);
    expect(observation.observed, isFalse);
    expect(observation.progress, Duration.zero);
    position(21150, 200);
    position(21350, 400);
    expect(observation.observed, isTrue);
  });

  test(
    'paused samples and backwards seeks reset resumed playback evidence',
    () {
      final observation = ResumedPlaybackObservation();
      void position(int milliseconds, int elapsed, {bool playing = true}) =>
          observation.observe(
            Duration(milliseconds: milliseconds),
            playing: playing,
            completed: false,
            elapsed: Duration(milliseconds: elapsed),
          );
      position(20000, 0);
      position(20200, 200);
      position(8000, 250);
      expect(observation.progress, Duration.zero);
      position(8200, 450);
      position(8400, 650, playing: false);
      expect(observation.observed, isFalse);
      expect(observation.progress, Duration.zero);
      position(8400, 800);
      position(8550, 950);
      position(8750, 1150);
      expect(observation.observed, isTrue);
    },
  );
}
