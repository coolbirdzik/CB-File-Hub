import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../local_ai/windows_process_reaper.dart';
import '../local_ai/speech_runtime.dart';
import '../local_ai/model_placement.dart';
import '../local_ai/subtitle_model_catalog.dart';
import 'gguf_speech_server.dart';

/// Native commands run in order. Killing this process also interrupts a native
/// decoder/inference call; no stale seek work can keep consuming CPU/GPU.
class SubtitleWorker {
  final String? executableOverride;
  final List<String> arguments;
  final bool preferGpu;
  final bool background;
  final bool batch;
  Future<void> _speechTail = Future<void>.value();
  final void Function(Process)? onProcessStarted;
  bool gpuRequested = false;
  bool _fellBack = false;
  ModelPlacement _nativePlacement = const ModelPlacement(ModelDevice.unloaded);
  ModelPlacement get placement {
    if (_stopped) return const ModelPlacement(ModelDevice.unloaded);
    final current = _speech?.placement ?? _nativePlacement;
    if (_fellBack && current.device == ModelDevice.cpu) {
      return const ModelPlacement(ModelDevice.fallback);
    }
    return current;
  }

  GgufSpeechServer? _speech;
  String? _modelPath;
  String? _runtimePath;
  Future<void>? _cpuRecovery;
  Future<void>? _launching, _closing;
  SubtitleWorker({
    this.executableOverride,
    this.arguments = const [],
    this.preferGpu = true,
    this.background = true,
    this.batch = false,
    this.onProcessStarted,
  });
  Process? _process;
  int? get processId => _process?.pid;
  final _pending = <int, Completer<Map<String, dynamic>>>{};
  int _nextId = 0;
  bool _stopped = false;

  static String get executablePath {
    final exe = File(Platform.resolvedExecutable).parent;
    final root = Platform.isMacOS ? '${exe.parent.path}/Helpers' : exe.path;
    return '$root/subtitles/cb-subtitle-worker${Platform.isWindows ? '.exe' : ''}';
  }

  static const vadModelFileName = 'ggml-silero-v6.2.0.bin';

  /// Silero VAD weights installed beside the helper (macOS keeps data in
  /// Resources). Whisper then skips chunks without speech.
  static String get vadModelPath {
    final exe = File(Platform.resolvedExecutable).parent;
    final root = Platform.isMacOS
        ? '${exe.parent.path}/Resources/subtitles'
        : '${exe.path}/subtitles';
    return '$root/$vadModelFileName';
  }

  /// Media requests wait behind the prefetched one; long chunks on a slow
  /// CPU legitimately take minutes. Other commands keep a fixed bound.
  static Duration timeoutFor(Map<String, Object?> command) {
    const base = Duration(minutes: 3);
    final media = command['duration_ms'];
    if (command['command'] != 'transcribe' || media is! int) return base;
    return base + Duration(milliseconds: media * 10);
  }

  static String runtimeForModel(String model) {
    if (model.toLowerCase().endsWith(SubtitleModelCatalog.nemotronArtifact)) {
      return '${File(Platform.resolvedExecutable).parent.path}/subtitles/nemo/cb-subtitle-nemo-worker.exe';
    }
    return executablePath;
  }

  Future<void> start(String model) async {
    _modelPath = model;
    _nativePlacement = const ModelPlacement(ModelDevice.loading);
    if (_stopped) throw StateError('Subtitle worker stopped');
    final path = _runtimePath = executableOverride ?? runtimeForModel(model);
    if (!await File(path).exists()) {
      throw StateError(
        'Subtitle runtime is missing. Rebuild or reinstall the desktop app.',
      );
    }
    final speechId = SubtitleModelCatalog.ggufSpeechId(model);
    if (speechId != null) {
      try {
        await _launch(path);
        gpuRequested = preferGpu && SpeechRuntime.supportsGpu;
        final cuda = batch && gpuRequested
            ? await SpeechRuntime.installedCuda()
            : null;
        if (cuda != null) {
          try {
            await _startSpeech(speechId, model, cudaBinary: cuda);
            return;
          } catch (_) {
            if (_stopped) rethrow;
            await _speech?.stop();
          }
        }
        await _startDefaultSpeech(speechId, model);
      } catch (_) {
        await stop();
        rethrow;
      }
      return;
    }
    await _launch(path);
    try {
      await _initialize(model, preferGpu);
    } catch (_) {
      if (_stopped || !preferGpu) rethrow;
      _fellBack = true;
      // A broken GPU driver/model upload must not leave subtitles unusable.
      // Restart in a fresh process so even a driver crash can fall back to CPU.
      await _closeProcess();
      if (_stopped) throw StateError('Subtitle processing cancelled');
      await _launch(path);
      await _initialize(model, false);
    }
  }

  Future<void> _startDefaultSpeech(String id, String model) async {
    try {
      await _startSpeech(id, model);
    } catch (_) {
      if (_stopped || !gpuRequested) rethrow;
      await _restartSpeechOnCpu();
    }
  }

  Future<void> _startSpeech(
    String id,
    String model, {
    String? cudaBinary,
  }) async {
    if (_stopped) throw StateError('Subtitle processing cancelled');
    final server = _speech = GgufSpeechServer(
      onProcessStarted: onProcessStarted,
      cudaBinary: cudaBinary,
      batch: batch,
      gpu: gpuRequested,
      background: background,
    );
    await server.start(id, model);
  }

  Future<void> _restartSpeechOnCpu() async {
    _fellBack = true;
    gpuRequested = false;
    await _speech?.stop();
    final model = _modelPath!;
    await _startSpeech(SubtitleModelCatalog.ggufSpeechId(model)!, model);
  }

  Future<void> _initialize(String model, bool gpu) async {
    final vad =
        executableOverride == null &&
            !model.toLowerCase().endsWith(SubtitleModelCatalog.nemotronArtifact)
        ? vadModelPath
        : null;
    final response = await request({
      'command': 'init',
      'model': model,
      'gpu': gpu,
      // The helper validates the file and recognizes without VAD otherwise.
      if (vad != null && await File(vad).exists()) 'vad_model': vad,
    });
    if (response['protocol'] != 1 || response['ready'] != true) {
      throw StateError('Incompatible subtitle runtime');
    }
    gpuRequested = gpu;
    _nativePlacement = switch (response['accelerated']) {
      true when response['warming'] == true => const ModelPlacement(
        ModelDevice.warming,
      ),
      true => const ModelPlacement(ModelDevice.gpu),
      false when gpu => const ModelPlacement(ModelDevice.fallback),
      _ when !gpu || response['accelerated'] == false => const ModelPlacement(
        ModelDevice.cpu,
      ),
      _ => const ModelPlacement(ModelDevice.unknown),
    };
    // Runtime initialization may adjust its own process priority. Reassert the
    // background budget once it is ready to accept recognition work.
    final process = _process;
    if (Platform.isWindows && background && process != null) {
      WindowsProcessReaper.instance.lowerPriority(process.pid);
    }
  }

  Future<void> _launch(String path) {
    if (_stopped) {
      return Future.error(StateError('Subtitle processing cancelled'));
    }
    return _launching = _launchProcess(
      path,
    ).whenComplete(() => _launching = null);
  }

  Future<void> _launchProcess(String path) async {
    final process = await Process.start(
      path,
      arguments,
      workingDirectory: File(path).parent.path,
      // Imported FFmpeg DLLs live at the app root. Keep the executable and
      // real Vulkan loader in subtitles/: moving them beside Flutter's
      // vulkan-1.dll would load the incompatible ANGLE loader.
      environment: Platform.isWindows
          ? {
              'PATH':
                  '${File(Platform.resolvedExecutable).parent.path};'
                  '${Platform.environment['PATH'] ?? ''}',
            }
          : null,
    );
    onProcessStarted?.call(process);
    if (_stopped) {
      process.kill();
      await process.exitCode;
      throw StateError('Subtitle processing cancelled');
    }
    _process = process;
    // IOSink.done can error asynchronously after a native process dies, even
    // if the request's own completer has already failed. Always observe it.
    unawaited(
      process.stdin.done.then<void>(
        (_) {},
        onError: (Object error) {
          if (identical(_process, process)) {
            _fail(
              StateError('Subtitle runtime exited or closed its input: $error'),
            );
          }
        },
      ),
    );
    if (Platform.isWindows) {
      WindowsProcessReaper.instance.assignProcess(
        process.pid,
        background: background,
      );
    }
    // Keep bounded native diagnostics instead of losing the reason a worker
    // died. Do not let a worker crash tear down the app or another job.
    var stderrTail = '';
    process.stderr.transform(const Utf8Decoder(allowMalformed: true)).listen((
      chunk,
    ) {
      stderrTail += chunk;
      if (stderrTail.length > 3000) {
        stderrTail = stderrTail.substring(stderrTail.length - 3000);
      }
    }, onError: (Object _) {});
    process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(
          (line) {
            if (!identical(_process, process)) return;
            try {
              final event = jsonDecode(line) as Map<String, dynamic>;
              final completer = _pending.remove(event['id']);
              if (completer == null) return;
              if (event['error'] != null) {
                completer.completeError(StateError(event['error'].toString()));
              } else {
                completer.complete(event);
              }
            } catch (_) {
              _fail(StateError('Invalid subtitle runtime response'));
            }
          },
          onError: (Object e) {
            if (identical(_process, process)) _fail(e);
          },
        );
    unawaited(
      process.exitCode.then((code) {
        if (identical(_process, process)) {
          final details =
              'Subtitle runtime exited (code $code)'
              '${stderrTail.trim().isEmpty ? '' : ': ${stderrTail.trim()}'}';
          _process = null;
          _nativePlacement = const ModelPlacement(ModelDevice.unloaded);
          if (code != 0) _recordCrash(details, process.pid);
          _fail(StateError(details));
        }
      }),
    );
  }

  Future<Map<String, dynamic>> request(Map<String, Object?> command) async {
    final process = _process;
    if (_stopped || process == null) {
      throw StateError('Subtitle runtime is unavailable');
    }
    if (_speech != null && command['command'] == 'transcribe') {
      // Decode and run VAD while the preceding chunk is being recognized.
      // Serialize GPU recovery as well as recognition so the next chunk
      // always sees the replacement server, even after an in-flight crash.
      final previous = _speechTail;
      final finished = Completer<void>();
      _speechTail = finished.future;
      try {
        final audio = await request({
          ...command,
          'command': 'speech_audio',
          'vad_model': vadModelPath,
        });
        await previous;
        while (!_stopped) {
          final server = _speech!;
          try {
            return await server
                .recognize(audio, command)
                .timeout(timeoutFor(command));
          } catch (_) {
            if (_stopped || !gpuRequested) rethrow;
            // Replay these exact VAD slices on CUDA -> Vulkan -> CPU.
            if (server.cudaBinary != null) {
              await server.stop();
              final model = _modelPath!;
              await _startDefaultSpeech(
                SubtitleModelCatalog.ggufSpeechId(model)!,
                model,
              );
            } else {
              await _restartSpeechOnCpu();
            }
          }
        }
        throw StateError('Subtitle processing cancelled');
      } catch (_) {
        await stop();
        rethrow;
      } finally {
        finished.complete();
      }
    }
    final id = ++_nextId;
    final completer = Completer<Map<String, dynamic>>();
    _pending[id] = completer;
    try {
      try {
        process.stdin.writeln(jsonEncode({...command, 'id': id}));
      } catch (error) {
        // Do not leave a pending completer or write to a dead pipe again.
        _pending.remove(id);
        throw StateError('Subtitle runtime exited or closed its input: $error');
      }
      final result = await completer.future.timeout(timeoutFor(command));
      if (command['command'] == 'transcribe') {
        _nativePlacement = switch (result['backend']) {
          'gpu' => const ModelPlacement(ModelDevice.gpu),
          'cpu-startup' => const ModelPlacement(ModelDevice.warming),
          'cpu' => ModelPlacement(
            gpuRequested ? ModelDevice.fallback : ModelDevice.cpu,
          ),
          _ => _nativePlacement,
        };
      }
      return result;
    } on TimeoutException {
      // A timed-out GPU init/request must permit a fresh CPU fallback, unless
      // the user explicitly cancelled the worker.
      await _closeProcess();
      if (!_stopped && gpuRequested && command['command'] == 'transcribe') {
        await (_cpuRecovery ??= _recoverOnCpu());
        return await request(command);
      }
      rethrow;
    } catch (error) {
      final failure = error.toString();
      if (!_stopped &&
          gpuRequested &&
          command['command'] == 'transcribe' &&
          (failure.contains('Subtitle runtime exited') ||
              failure.contains('Speech recognition failed'))) {
        await (_cpuRecovery ??= _recoverOnCpu());
        return await request(command);
      }
      rethrow;
    } finally {
      _pending.remove(id);
    }
  }

  static void _recordCrash(String details, int processId) {
    try {
      final file = File(
        '${Directory.systemTemp.path}/cb-subtitle-worker-crashes.log',
      );
      // Keep a bounded local trace, useful even when the Flutter console is gone.
      final mode = file.existsSync() && file.lengthSync() > 256 * 1024
          ? FileMode.write
          : FileMode.append;
      file.writeAsStringSync(
        '${DateTime.now().toIso8601String()} pid=$processId $details\n',
        mode: mode,
      );
    } catch (_) {
      // Diagnostics must never crash the application.
    }
  }

  Future<void> _recoverOnCpu() async {
    _fellBack = true;
    _nativePlacement = const ModelPlacement(ModelDevice.loading);
    await _closeProcess();
    if (_stopped) throw StateError('Subtitle processing cancelled');
    await _launch(_runtimePath ?? executableOverride ?? executablePath);
    await _initialize(_modelPath!, false);
  }

  void _fail(Object error) {
    final requests = _pending.values.toList();
    _pending.clear();
    for (final request in requests) {
      if (!request.isCompleted) request.completeError(error);
    }
  }

  Future<void> stop() async {
    _stopped = true;
    final launching = _launching;
    final server = _speech;
    await Future.wait([_closeProcess(), if (server != null) server.stop()]);
    if (launching != null) {
      try {
        await launching;
      } catch (_) {
        // A cancelled launch waits for its child to exit before throwing.
      }
    }
  }

  /// Closes the helper's media input so the video can be moved or deleted
  /// while the loaded model waits for the next one.
  Future<void> releaseInput() async {
    final response = await request({'command': 'release'});
    if (response['released'] != true) {
      throw StateError('Subtitle runtime did not release its input');
    }
  }

  Future<void> _closeProcess() =>
      _closing ??= _terminateProcess().whenComplete(() => _closing = null);

  Future<void> _terminateProcess() async {
    final process = _process;
    _process = null;
    _fail(StateError('Subtitle processing cancelled'));
    if (process == null) return;
    process.kill();
    try {
      await process.exitCode.timeout(const Duration(seconds: 3));
    } on TimeoutException {
      process.kill(ProcessSignal.sigkill);
      await process.exitCode.timeout(const Duration(seconds: 5));
    }
  }
}

/// Keeps a loaded speech worker between batch videos, so a queue of short
/// clips does not reload (and re-warm) the model for every file.
///
/// A lease returns its worker only when it is healthy and idle; anything
/// else (a failure, a request still running, a GPU→CPU fallback) stops it
/// as before. [drain] stops idle workers, e.g. when the queue pauses or
/// yields to playback, and refuses workers leased before the drain.
class SubtitleWorkerPool {
  final SubtitleWorker Function() create;
  final Duration idleTimeout;
  final _idle = <_IdleSubtitleWorker>[];
  final _returning = <Future<void>>{};
  int _epoch = 0;

  SubtitleWorkerPool({
    required this.create,
    this.idleTimeout = const Duration(seconds: 30),
  });

  /// Idle workers, for tests and diagnostics.
  int get idleCount => _idle.length;

  SubtitleWorker lease() => PooledSubtitleWorker._(this, _epoch);

  /// The next job usually starts while the previous lease is still handing
  /// its worker back; wait for that (bounded by the release timeout).
  Future<SubtitleWorker?> _take(String model) async {
    if (_returning.isNotEmpty) await Future.wait([..._returning]);
    for (final idle in _idle) {
      if (idle.model == model && idle.worker.processId != null) {
        _idle.remove(idle);
        idle.timer.cancel();
        return idle.worker;
      }
    }
    return null;
  }

  Future<void> _giveBack(String model, SubtitleWorker worker, int epoch) {
    final returning = _return(model, worker, epoch);
    _returning.add(returning);
    return returning.whenComplete(() => _returning.remove(returning));
  }

  Future<void> _return(String model, SubtitleWorker worker, int epoch) async {
    try {
      if (epoch != _epoch) throw StateError('Subtitle worker pool drained');
      await worker.releaseInput().timeout(const Duration(seconds: 5));
      if (epoch != _epoch || worker.processId == null) {
        throw StateError('Subtitle worker pool drained');
      }
    } catch (_) {
      await worker.stop();
      return;
    }
    // One idle worker per model is enough to bridge consecutive jobs.
    for (final old in _idle.where((idle) => idle.model == model).toList()) {
      _idle.remove(old);
      old.timer.cancel();
      unawaited(old.worker.stop());
    }
    late final _IdleSubtitleWorker idle;
    idle = _IdleSubtitleWorker(
      model,
      worker,
      Timer(idleTimeout, () {
        if (_idle.remove(idle)) unawaited(worker.stop());
      }),
    );
    _idle.add(idle);
  }

  Future<void> drain() async {
    _epoch++;
    final idle = [..._idle];
    _idle.clear();
    await Future.wait([
      for (final entry in idle) ...[
        Future<void>.sync(entry.timer.cancel),
        entry.worker.stop(),
      ],
    ]);
  }
}

class _IdleSubtitleWorker {
  final String model;
  final SubtitleWorker worker;
  final Timer timer;
  _IdleSubtitleWorker(this.model, this.worker, this.timer);
}

/// A session's handle to a pooled worker. The session uses it exactly like
/// a dedicated [SubtitleWorker]; only [stop] differs.
class PooledSubtitleWorker extends SubtitleWorker {
  final SubtitleWorkerPool _pool;
  final int _epoch;
  SubtitleWorker? _inner;
  String? _model;
  bool _started = false, _healthy = true, _ended = false, _gpuAtStart = false;
  int _inFlight = 0;

  PooledSubtitleWorker._(this._pool, this._epoch);

  @override
  int? get processId => _inner?.processId;

  @override
  bool get gpuRequested => _inner?.gpuRequested ?? false;

  @override
  ModelPlacement get placement =>
      _inner?.placement ?? const ModelPlacement(ModelDevice.unloaded);

  @override
  Future<void> start(String model) async {
    if (_ended) throw StateError('Subtitle processing cancelled');
    _model = model;
    final reused = await _pool._take(model);
    final worker = _inner = reused ?? _pool.create();
    if (reused == null) {
      try {
        await worker.start(model);
      } catch (_) {
        _healthy = false;
        rethrow;
      }
    }
    if (_ended) {
      await worker.stop();
      throw StateError('Subtitle processing cancelled');
    }
    _gpuAtStart = worker.gpuRequested;
    _started = true;
  }

  @override
  Future<Map<String, dynamic>> request(Map<String, Object?> command) async {
    final worker = _inner;
    if (_ended || worker == null) {
      throw StateError('Subtitle runtime is unavailable');
    }
    _inFlight++;
    try {
      return await worker.request(command);
    } catch (_) {
      _healthy = false;
      rethrow;
    } finally {
      _inFlight--;
    }
  }

  @override
  Future<void> stop() async {
    if (_ended) return;
    _ended = true;
    final worker = _inner;
    _inner = null;
    if (worker == null) return;
    final model = _model;
    // Stopping also interrupts native work, which a seek or a failure relies
    // on. Only a clean, idle worker in its original mode goes back.
    if (model == null ||
        !_started ||
        !_healthy ||
        _inFlight > 0 ||
        worker.processId == null ||
        worker.gpuRequested != _gpuAtStart) {
      await worker.stop();
      return;
    }
    await _pool._giveBack(model, worker, _epoch);
  }
}
