import 'dart:async';

import 'package:cb_file_manager/services/media/subtitle_worker.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeWorker extends SubtitleWorker {
  int starts = 0;
  bool stopped = false, failNext = false;
  Completer<Map<String, dynamic>>? gate;
  final commands = <String>[];

  @override
  int? get processId => stopped ? null : 42;

  @override
  Future<void> start(String model) async {
    starts++;
    gpuRequested = true;
  }

  @override
  Future<Map<String, dynamic>> request(Map<String, Object?> command) async {
    commands.add(command['command']! as String);
    if (command['command'] == 'release') return {'released': true};
    if (failNext) {
      failNext = false;
      throw StateError('Speech recognition failed');
    }
    return gate?.future ?? {'segments': <Object>[]};
  }

  @override
  Future<void> stop() async => stopped = true;
}

void main() {
  late List<_FakeWorker> created;
  late SubtitleWorkerPool pool;
  setUp(() {
    created = [];
    pool = SubtitleWorkerPool(
      create: () {
        final worker = _FakeWorker();
        created.add(worker);
        return worker;
      },
      idleTimeout: const Duration(seconds: 5),
    );
  });
  tearDown(() => pool.drain());

  Future<SubtitleWorker> started(String model) async {
    final lease = pool.lease();
    await lease.start(model);
    return lease;
  }

  test('a finished job hands its loaded worker to the next one', () async {
    final first = await started('small.bin');
    await first.request({'command': 'transcribe'});
    await first.stop();
    expect(pool.idleCount, 1);
    expect(created.single.stopped, isFalse);
    // The media file is closed before the worker waits in the pool.
    expect(created.single.commands, ['transcribe', 'release']);

    final second = await started('small.bin');
    expect(created, hasLength(1));
    expect(created.single.starts, 1); // No reload.
    expect(pool.idleCount, 0);
    await second.request({'command': 'transcribe'});
    expect(second.processId, 42);
  });

  test('the next job waits for a hand-back still in progress', () async {
    final first = await started('small.bin');
    final returning = first.stop(); // Not awaited, as in session.dispose.
    final second = await started('small.bin');
    await returning;
    expect(created, hasLength(1));
    expect(second.processId, 42);
  });

  test('another model starts its own worker', () async {
    await (await started('small.bin')).stop();
    await started('turbo.bin');
    expect(created, hasLength(2));
    expect(created.first.stopped, isFalse); // Still idle for small.bin.
  });

  test('a failed, busy or fallen-back worker is stopped, not pooled', () async {
    final failed = await started('small.bin');
    created.last.failNext = true;
    await expectLater(
      failed.request({'command': 'transcribe'}),
      throwsStateError,
    );
    await failed.stop();
    expect(created.last.stopped, isTrue);

    final busy = await started('small.bin');
    created.last.gate = Completer<Map<String, dynamic>>();
    unawaited(busy.request({'command': 'transcribe'}));
    await busy.stop(); // A seek relies on stop interrupting native work.
    expect(created.last.stopped, isTrue);

    final fallback = await started('small.bin');
    created.last.gpuRequested = false; // Recovered on CPU mid-job.
    await fallback.stop();
    expect(created.last.stopped, isTrue);
    expect(pool.idleCount, 0);
  });

  test('drain stops idle workers and refuses older leases', () async {
    await (await started('small.bin')).stop();
    final running = await started('turbo.bin');
    await pool.drain();
    expect(created.first.stopped, isTrue);
    await running.stop(); // Leased before the drain.
    expect(created.last.stopped, isTrue);
    expect(pool.idleCount, 0);

    await (await started('turbo.bin')).stop(); // Leased after the drain.
    expect(pool.idleCount, 1);
  });

  test('an idle worker stops after the idle timeout', () async {
    pool = SubtitleWorkerPool(
      create: () {
        final worker = _FakeWorker();
        created.add(worker);
        return worker;
      },
      idleTimeout: const Duration(milliseconds: 30),
    );
    await (await started('small.bin')).stop();
    expect(pool.idleCount, 1);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(pool.idleCount, 0);
    expect(created.single.stopped, isTrue);
  });

  test('transcribe timeouts grow with the requested media', () {
    expect(
      SubtitleWorker.timeoutFor({'command': 'init'}),
      const Duration(minutes: 3),
    );
    expect(
      SubtitleWorker.timeoutFor({
        'command': 'transcribe',
        'duration_ms': 30000,
      }),
      const Duration(minutes: 8),
    );
  });
}
