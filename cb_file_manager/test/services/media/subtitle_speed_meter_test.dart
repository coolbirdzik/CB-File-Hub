import 'package:cb_file_manager/services/media/subtitle_batch/subtitle_speed_meter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DateTime clock;
  late SubtitleSpeedMeter meter;
  setUp(() {
    clock = DateTime(2026, 11, 30, 12);
    meter = SubtitleSpeedMeter(now: () => clock)..reset();
  });
  void wait(int seconds) => clock = clock.add(Duration(seconds: seconds));

  test('media time per wall time, after a short warm-up', () {
    wait(1);
    meter.add(29200);
    expect(meter.speed, isNull); // Under 3 s: model loading dominates.
    wait(4);
    meter.add(29200);
    expect(meter.speed, closeTo(58400 / 5000, 1e-9));
  });

  test('only the last minute counts, and a stall decays to zero', () {
    wait(10);
    meter.add(600000); // A fast start: 60×.
    wait(50);
    meter.add(30000);
    expect(meter.speed, closeTo(630000 / 60000, 1e-9));
    wait(30); // The 600 s step is now older than the window.
    expect(meter.speed, closeTo(30000 / 60000, 1e-9));
    wait(60);
    expect(meter.speed, 0);
  });

  test('without a sample there is no speed', () {
    expect(SubtitleSpeedMeter(now: () => clock).speed, isNull);
  });

  test('formats a few significant digits', () {
    expect(formatSubtitleSpeed(84.6), '85×');
    expect(formatSubtitleSpeed(12.04), '12×');
    expect(formatSubtitleSpeed(2.46), '2.5×');
    expect(formatSubtitleSpeed(0.483), '0.48×');
  });
}
