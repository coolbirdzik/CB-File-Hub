/// Wall-clock costs of one successfully committed chunk. Native worker times
/// exclude Dart scheduling; translation includes waiting for the shared server.
/// Missing stages (e.g. same-language subtitles) are not zero-cost samples.
class SubtitleChunkTiming {
  final int mediaMs;
  final double? decodeMs, recognitionMs, translationMs, cacheMs;

  const SubtitleChunkTiming({
    required this.mediaMs,
    this.decodeMs,
    this.recognitionMs,
    this.translationMs,
    this.cacheMs,
  });

  factory SubtitleChunkTiming.fromWorker({
    required int mediaMs,
    required Map<String, dynamic> result,
    Duration? translation,
    Duration? cache,
  }) {
    final timings = result['timings'];
    double? time(String key) {
      final value = timings is Map ? timings[key] : null;
      return value is num && value.isFinite && value >= 0
          ? value.toDouble()
          : null;
    }

    final asr = time('asr_ms');
    final recognition = asr == null ? null : asr + (time('detect_ms') ?? 0);
    return SubtitleChunkTiming(
      mediaMs: mediaMs,
      decodeMs: time('decode_ms'),
      // The worker emits zero ASR/detection times when silence bypasses them.
      recognitionMs: recognition == null || recognition == 0
          ? null
          : recognition,
      translationMs: translation == null
          ? null
          : translation.inMicroseconds / 1000,
      cacheMs: cache == null ? null : cache.inMicroseconds / 1000,
    );
  }
}

/// Aggregated stage cost, not overall queue throughput: stages and jobs may
/// overlap. Media-weighted speed and mean chunk latency remain comparable.
class SubtitleStageTiming {
  final int chunks, mediaMs;
  final double elapsedMs;
  const SubtitleStageTiming(this.chunks, this.mediaMs, this.elapsedMs);

  double get averageMs => elapsedMs / chunks;
  double? get speed => elapsedMs > 0 ? mediaMs / elapsedMs : null;
}

class SubtitleStageTimings {
  final SubtitleStageTiming? decode, recognition, translation, cache;
  const SubtitleStageTimings({
    this.decode,
    this.recognition,
    this.translation,
    this.cache,
  });

  factory SubtitleStageTimings.summarize(Iterable<SubtitleChunkTiming> chunks) {
    final samples = chunks.toList();
    SubtitleStageTiming? summarize(double? Function(SubtitleChunkTiming) read) {
      var count = 0, mediaMs = 0;
      var elapsedMs = 0.0;
      for (final chunk in samples) {
        final time = read(chunk);
        if (time == null || chunk.mediaMs <= 0) continue;
        count++;
        mediaMs += chunk.mediaMs;
        elapsedMs += time;
      }
      return count == 0 ? null : SubtitleStageTiming(count, mediaMs, elapsedMs);
    }

    return SubtitleStageTimings(
      decode: summarize((c) => c.decodeMs),
      recognition: summarize((c) => c.recognitionMs),
      translation: summarize((c) => c.translationMs),
      cache: summarize((c) => c.cacheMs),
    );
  }
}
