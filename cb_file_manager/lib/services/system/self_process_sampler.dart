import 'dart:ffi';
import 'dart:io';

import 'system_resources.dart';

/// Apple and Android fallback where the per-PID sampler is unavailable.
/// libc clock() reports process CPU microseconds on Darwin and Bionic.
SystemResourceSampler selfProcessSampler({
  int Function()? cpuMicros,
  int Function()? elapsedMicros,
}) {
  final wall = Stopwatch()..start();
  final elapsed = elapsedMicros ?? () => wall.elapsedMicroseconds;
  final cpu = cpuMicros ?? _processClock();
  var lastWall = elapsed();
  var lastCpu = cpu?.call();
  return () async {
    final now = elapsed();
    final ticks = cpu?.call();
    final before = lastCpu;
    final delta = now - lastWall;
    lastWall = now;
    lastCpu = ticks;
    return SystemResourceSample(
      processRamUsed: ProcessInfo.currentRss,
      cpu:
          delta >= 100000 &&
              before != null &&
              before >= 0 &&
              ticks != null &&
              ticks >= before
          ? ((ticks - before) / delta / Platform.numberOfProcessors).clamp(
              0.0,
              1.0,
            )
          : null,
    );
  };
}

int Function()? _processClock() {
  if (!Platform.isMacOS && !Platform.isIOS && !Platform.isAndroid) return null;
  try {
    return DynamicLibrary.process()
        .lookupFunction<Long Function(), int Function()>('clock');
  } catch (_) {
    return null;
  }
}
