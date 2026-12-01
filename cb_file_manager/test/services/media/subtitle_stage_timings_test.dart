import 'package:cb_file_manager/services/media/subtitle_stage_timings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'native detection is included in ASR time, missing stages stay missing',
    () {
      final sample = SubtitleChunkTiming.fromWorker(
        mediaMs: 29000,
        result: {
          'timings': {'decode_ms': 12.5, 'detect_ms': 150, 'asr_ms': 350},
        },
        translation: const Duration(milliseconds: 2000),
      );
      expect(sample.decodeMs, 12.5);
      expect(sample.recognitionMs, 500);
      expect(sample.translationMs, 2000);
      expect(sample.cacheMs, isNull);
      final missing = SubtitleChunkTiming.fromWorker(mediaMs: 5000, result: {});
      expect(missing.decodeMs, isNull);
      expect(missing.recognitionMs, isNull);
      final silent = SubtitleChunkTiming.fromWorker(
        mediaMs: 29000,
        result: {
          'timings': {'decode_ms': 10, 'detect_ms': 0, 'asr_ms': 0},
        },
      );
      expect(silent.decodeMs, 10);
      expect(silent.recognitionMs, isNull);
    },
  );

  test('stage speeds use only media covered by measured stages', () {
    final summary = SubtitleStageTimings.summarize(const [
      SubtitleChunkTiming(
        mediaMs: 29000,
        decodeMs: 10,
        recognitionMs: 500,
        translationMs: 2000,
      ),
      SubtitleChunkTiming(
        mediaMs: 1000,
        decodeMs: 2,
        recognitionMs: 100,
        cacheMs: 3,
      ),
    ]);
    expect(summary.decode!.averageMs, 6);
    expect(summary.recognition!.speed, 50);
    expect(summary.translation!.speed, 14.5);
    expect(summary.translation!.chunks, 1);
    expect(summary.cache!.averageMs, 3);
    expect(SubtitleStageTimings.summarize([]).recognition, isNull);
  });
}
