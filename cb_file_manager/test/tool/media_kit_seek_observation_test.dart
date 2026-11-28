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
}
