import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../models/local_ai/local_ai_advisor_model.dart';
import '../../utils/app_logger.dart';
import 'windows_process_reaper.dart';
import 'llama_cpp_chat_client.dart';
import 'llama_cpp_server_launch.dart';
import 'model_placement.dart';

/// Local chat runtime backed by a bundled llama-server process.
///
/// Instead of calling llama.cpp through FFI inside a Dart isolate (which
/// crashes during GPU tensor upload because Vulkan is initialized on a
/// non-main thread and conflicts with the Flutter engine's own GPU use), this
/// runtime launches the official `llama-server.exe` as a separate OS process
/// and talks to it over HTTP. The server is the same binary that runs fine
/// standalone, so GPU offload via the bundled Vulkan backend works reliably.
/// Android launches the APK's native CPU executable from nativeLibraryDir.
/// macOS resolves its signed, architecture-specific bundle helper via AppKit.
///
/// The server process is started once for a given (model, context size) pair
/// and reused across requests. It is only restarted when the selected model or
/// the configured context window changes.
class GgufLlamaCppLocalAiChatRuntime
    implements
        LocalAiChatRuntime,
        LocalAiConversationRuntime,
        LocalAiDirectConversationRuntime,
        LocalAiModelFileHolder {
  /// GPU layers to offload. 99 offloads all layers to the GPU (via the bundled
  /// Vulkan backend); the server falls back to CPU for layers the GPU cannot
  /// fit. Set to 0 to force CPU-only inference.
  final int nGpuLayers;

  /// Windows server filename. Android and macOS resolve their native helpers.
  final String serverExecutableName;

  /// Maximum number of tokens the model may generate for a single response
  /// (llama.cpp `n_predict`). This is the response-length cap and is distinct
  /// from the context window (`maxTokens`), which bounds prompt + history +
  /// output. It is additionally clamped to never exceed the context window.
  /// Set to -1 to let the model generate until it emits an end-of-sequence
  /// token (bounded only by the context window).
  final int maxResponseTokens;
  final int? parallelSlots, threads;
  final bool allowCpuFallback;
  final bool? backgroundInference;
  final bool reportPlacement;
  ModelPlacement _placement = const ModelPlacement(ModelDevice.unloaded);
  ModelPlacement get placement => _disposed || _serverProcess == null
      ? const ModelPlacement(ModelDevice.unloaded)
      : _placement;
  final void Function(Process)? onProcessStarted;
  bool _cpuFallback = false;
  Process? _lostGpuProcess;
  Future<void>? _deviceRecovery;

  GgufLlamaCppLocalAiChatRuntime({
    this.nGpuLayers = 99,
    this.serverExecutableName = 'llama-server.exe',
    this.maxResponseTokens = 2048,
    this.serverLaunchOverride,
    this.parallelSlots,
    this.threads,
    this.allowCpuFallback = false,
    this.backgroundInference,
    this.reportPlacement = false,
    this.onProcessStarted,
  });

  bool get _background => backgroundInference ?? parallelSlots == 1;

  Process? _serverProcess;
  Future<void>? _serverClosing;
  bool _disposed = false;
  int? _serverPort;
  String? _loadedModelPath;
  int? _loadedContextSize;

  final HttpClient _httpClient = HttpClient();
  Future<void>? _preparation;
  String? _preparationPath;
  int? _preparationTokens;
  final LlamaCppServerLaunch? serverLaunchOverride;

  /// Preload a dedicated runtime while another model recognizes speech.
  /// Sending waits for the same preparation instead of starting another server.
  Future<void> prepareModel({
    required InstalledLocalModel model,
    int contextTokens = 2048,
  }) {
    if (_preparation != null &&
        _preparationPath == model.localPath &&
        _preparationTokens == contextTokens) {
      return _preparation!;
    }
    final previous = _preparation;
    _preparationPath = model.localPath;
    _preparationTokens = contextTokens;
    return _preparation = () async {
      if (previous != null) {
        try {
          await previous;
        } catch (_) {
          /* A new preparation may retry. */
        }
      }
      await _prepareModel(model, contextTokens);
    }();
  }

  Future<void> _prepareModel(
    InstalledLocalModel model,
    int contextTokens,
  ) async {
    if (_disposed) throw StateError('Local AI runtime disposed');
    if (_serverProcess != null &&
        (_loadedModelPath != model.localPath ||
            _loadedContextSize != contextTokens)) {
      await _stopServer();
    }
    if (_serverProcess == null) {
      await for (final _ in _startServer(
        modelPath: model.localPath,
        maxTokens: contextTokens,
      )) {}
    }
  }

  /// A shared subtitle server is pinned to one model and context. Coalesce
  /// both the first load and a replacement after an unexpected server exit.
  Future<void> prepareSharedModel({
    required InstalledLocalModel model,
    required int contextTokens,
  }) async {
    final previous = _preparation;
    if (previous != null) {
      try {
        await previous;
      } catch (_) {
        if (identical(_preparation, previous)) _preparation = null;
        rethrow;
      }
      if (_serverProcess == null && identical(_preparation, previous)) {
        _preparation = null;
      }
    }
    final preparing = prepareModel(model: model, contextTokens: contextTokens);
    try {
      await preparing;
    } catch (_) {
      if (identical(_preparation, preparing)) _preparation = null;
      rethrow;
    }
  }

  /// Use a caller-owned connection: cancelling one video must not close the
  /// other videos' requests or restart their shared server.
  Stream<String> sendPreparedDirectConversationStream({
    required InstalledLocalModel model,
    required List<Map<String, String>> messages,
    required HttpClient requestClient,
    required int contextTokens,
  }) async* {
    // Another request may have discovered a lost device after this lease's
    // preparation completed. Wait for its single replacement process.
    if (_deviceRecovery != null &&
        identical(_preparation, _deviceRecovery) &&
        _preparationPath == model.localPath &&
        _preparationTokens == contextTokens) {
      await _deviceRecovery;
    }
    if (_disposed ||
        _serverProcess == null ||
        _loadedModelPath != model.localPath ||
        _loadedContextSize != contextTokens) {
      throw StateError('Shared subtitle translation server is not ready');
    }
    yield* _streamWithDeviceRecovery(
      model: model,
      contextTokens: contextTokens,
      client: requestClient,
      messages: [
        {'role': 'system', 'content': 'You are a helpful assistant.'},
        ...messages,
      ],
      maxResponseTokens: maxResponseTokens,
      catalogId: model.catalogId,
      enableThinking: false,
    );
  }

  /// Vulkan device loss invalidates the entire device/context, not just the
  /// failed completion. All concurrent requests on that process share one
  /// CPU replacement, even when the old server exits without another SSE
  /// error. Never replay a stream after content has reached its caller.
  Stream<String> _streamWithDeviceRecovery({
    required InstalledLocalModel model,
    required int contextTokens,
    required HttpClient client,
    required List<Map<String, String>> messages,
    required int maxResponseTokens,
    required String catalogId,
    bool? enableThinking,
  }) async* {
    for (var attempt = 0; ; attempt++) {
      final process = _serverProcess;
      final port = _serverPort;
      if (_disposed ||
          process == null ||
          port == null ||
          _loadedModelPath != model.localPath ||
          _loadedContextSize != contextTokens) {
        throw StateError('Local AI server is not ready after startup.');
      }
      var emitted = false;
      try {
        await for (final chunk in LlamaCppChatClient(client).stream(
          baseUri: Uri.parse('http://127.0.0.1:$port'),
          messages: messages,
          maxResponseTokens: maxResponseTokens,
          catalogId: catalogId,
          enableThinking: enableThinking,
        )) {
          emitted = true;
          yield chunk;
        }
        return;
      } catch (error) {
        final recovery = _recoverLostDevice(
          error,
          process,
          model,
          contextTokens,
        );
        if (recovery == null) rethrow;
        await recovery;
        if (emitted || attempt > 0) {
          // The subtitle queue will retry the unfinished chunk from its last
          // committed cache range. Replaying here would duplicate partial text.
          throw StateError(
            'Subtitle runtime is unavailable (translation): $error',
          );
        }
        // No text escaped from this call. Retry once on the recovered server.
      }
    }
  }

  Future<void>? _recoverLostDevice(
    Object error,
    Process process,
    InstalledLocalModel model,
    int contextTokens,
  ) {
    if (_disposed) return null;
    if (identical(process, _lostGpuProcess)) return _deviceRecovery;
    final message = error.toString().toLowerCase();
    if (!allowCpuFallback ||
        _cpuFallback ||
        nGpuLayers <= 0 ||
        !(message.contains('errordevicelost') ||
            message.contains('vk_error_device_lost')) ||
        (_serverProcess != null && !identical(_serverProcess, process))) {
      return null;
    }
    _lostGpuProcess = process;
    _cpuFallback = true;
    AppLogger.warning(
      '[LocalAI] Vulkan device lost during generation; replacing server on CPU.',
    );
    final closing = _stopServer();
    // Publish the same preparation barrier before yielding to any other
    // lease, so no caller can start a second replacement or reuse the old one.
    final recovery = () async {
      try {
        await closing;
        await _prepareModel(model, contextTokens);
      } catch (error) {
        throw StateError(
          'Subtitle runtime is unavailable (translation): GPU recovery failed: $error',
        );
      }
    }();
    _preparationPath = model.localPath;
    _preparationTokens = contextTokens;
    _preparation = recovery;
    return _deviceRecovery = recovery;
  }

  /// Kill-on-close Job Object so the OS reaps the server if the app dies.
  final WindowsProcessReaper _killOnCloseJob = WindowsProcessReaper.instance;

  @override
  Future<String> sendMessage({
    required InstalledLocalModel model,
    required String message,
    String? systemPrompt,
    int maxTokens = 4096,
  }) async {
    final buffer = StringBuffer();
    await for (final chunk in sendMessageStream(
      model: model,
      message: message,
      systemPrompt: systemPrompt,
      maxTokens: maxTokens,
    )) {
      // Skip status messages so the returned string is pure model output.
      if (chunk.startsWith(_statusPrefix)) continue;
      buffer.write(chunk);
    }
    return buffer.toString().trim();
  }

  @override
  Stream<String> sendMessageStream({
    required InstalledLocalModel model,
    required String message,
    String? systemPrompt,
    int maxTokens = 4096,
  }) {
    if (!model.localPath.toLowerCase().endsWith('.gguf')) {
      return Stream.error(
        UnsupportedError(
          'GgufLlamaCppLocalAiChatRuntime only supports .gguf artifacts. '
          'Got: ${model.localPath}',
        ),
      );
    }

    return sendConversationStream(
      model: model,
      messages: [
        {'role': 'user', 'content': message},
      ],
      systemPrompt: systemPrompt,
      maxTokens: maxTokens,
    );
  }

  @override
  Stream<String> sendConversationStream({
    required InstalledLocalModel model,
    required List<Map<String, String>> messages,
    String? systemPrompt,
    int maxTokens = 4096,
  }) => _sendConversationStream(
    model: model,
    messages: messages,
    systemPrompt: systemPrompt,
    maxTokens: maxTokens,
  );

  @override
  Stream<String> sendDirectConversationStream({
    required InstalledLocalModel model,
    required List<Map<String, String>> messages,
    String? systemPrompt,
    int maxTokens = 4096,
  }) => _sendConversationStream(
    model: model,
    messages: messages,
    systemPrompt: systemPrompt,
    maxTokens: maxTokens,
    enableThinking: false,
  );

  Stream<String> _sendConversationStream({
    required InstalledLocalModel model,
    required List<Map<String, String>> messages,
    String? systemPrompt,
    int maxTokens = 4096,
    bool? enableThinking,
  }) async* {
    final preparation = _preparation;
    if (preparation != null) await preparation;
    final modelPath = model.localPath;
    // Restart the server if the model or context window changed.
    final needsRestart =
        _serverProcess != null &&
        (_loadedModelPath != modelPath || _loadedContextSize != maxTokens);
    if (needsRestart) {
      await _stopServer();
    }

    if (_serverProcess == null) {
      yield* _startServer(modelPath: modelPath, maxTokens: maxTokens);
    }

    final port = _serverPort;
    if (port == null) {
      throw StateError('Local AI server is not ready after startup.');
    }

    final nPredict = maxResponseTokens < 0
        ? maxTokens
        : (maxResponseTokens < maxTokens ? maxResponseTokens : maxTokens);
    yield* _streamWithDeviceRecovery(
      model: model,
      contextTokens: maxTokens,
      client: _httpClient,
      messages: [
        {
          'role': 'system',
          'content': systemPrompt?.trim().isNotEmpty == true
              ? systemPrompt!.trim()
              : 'You are a helpful assistant.',
        },
        ...messages,
      ],
      maxResponseTokens: nPredict,
      catalogId: model.catalogId,
      enableThinking: enableThinking,
    );
  }

  /// Launches the bundled server, waits for the /health endpoint to
  /// report ready, and yields `[STATUS]` progress messages while loading.
  Stream<String> _startServer({
    required String modelPath,
    required int maxTokens,
  }) async* {
    if (_disposed) throw StateError('Local AI runtime disposed');
    final launch =
        serverLaunchOverride ??
        await LlamaCppServerLaunch.resolve(
          platform: defaultTargetPlatform,
          desktopExecutableName: serverExecutableName,
        );
    final serverPath = launch.executablePath;
    if (!File(serverPath).existsSync()) {
      throw StateError(
        'Bundled local AI server not found at $serverPath. '
        '${launch.isAndroid ? 'Rebuild and reinstall the APK with its native runtime.' : 'Ensure $serverExecutableName is shipped in the "llama" subfolder next to the app executable.'}',
      );
    }
    if (!File(modelPath).existsSync()) {
      throw FileSystemException('Local model file not found', modelPath);
    }

    yield '${_statusPrefix}Starting local AI server...';

    final port = await _findFreePort();
    if (_disposed) return;
    final process = await Process.start(
      serverPath,
      launch.arguments(
        modelPath: modelPath,
        port: port,
        contextTokens: maxTokens,
        gpuLayers: _cpuFallback ? 0 : nGpuLayers,
        parallelSlots: parallelSlots,
        threads: threads,
        boundedInference: backgroundInference == true,
      ),
      workingDirectory: launch.workingDirectory,
      environment: reportPlacement
          ? {...?launch.environment, 'LLAMA_ARG_LOG_VERBOSITY': '4'}
          : launch.environment,
    );
    onProcessStarted?.call(process);
    if (_disposed) {
      process.kill();
      await process.exitCode;
      return;
    }
    _serverProcess = process;
    _placement = const ModelPlacement(ModelDevice.loading);
    final report = reportPlacement ? LlamaLoadReport() : null;
    _serverPort = port;

    // Assign the server to a kill-on-close Job Object so Windows terminates it
    // automatically if this app process dies (crash, taskkill, or normal exit),
    // preventing orphaned llama-server.exe processes that would hold VRAM/port.
    if (Platform.isWindows) {
      _killOnCloseJob.assignProcess(process.pid, background: _background);
    }

    // Drain output so the process does not block on a full pipe buffer.
    process.stdout.drain<void>();
    // Preserve a bounded tail: Android loader/model errors used to disappear
    // into drain(), leaving only a generic readiness failure in the UI.
    var stderrTail = '';
    final stderrDone = process.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen((chunk) {
          if (report != null) {
            if (_loadedModelPath != null ||
                !identical(_serverProcess, process)) {
              return;
            }
            report.add(chunk);
          }
          stderrTail += chunk;
          if (stderrTail.length > 8192) {
            stderrTail = stderrTail.substring(stderrTail.length - 8192);
          }
        })
        .asFuture<void>();

    // Surface early process death (e.g. bad model, port in use).
    unawaited(
      process.exitCode.then((code) {
        if (identical(_serverProcess, process)) {
          AppLogger.error(
            '[LocalAI] llama-server exited unexpectedly: '
            'pid=${process.pid}, exit=$code '
            '(0x${(code & 0xffffffff).toRadixString(16).padLeft(8, '0')}).',
          );
          _serverProcess = null;
          _serverPort = null;
          _loadedModelPath = null;
          _loadedContextSize = null;
        }
      }),
    );

    yield '${_statusPrefix}Loading model (this may take 10-30 seconds)...';

    final ready = await _waitForHealth(port, process);
    if (!ready) {
      await _stopServer();
      await stderrDone.timeout(const Duration(seconds: 2), onTimeout: () {});
      final details = stderrTail.trim();
      if (allowCpuFallback && !_cpuFallback && nGpuLayers > 0 && !_disposed) {
        _cpuFallback = true;
        AppLogger.warning(
          '[LocalAI] GPU model startup failed; retrying on CPU.',
        );
        yield '${_statusPrefix}GPU unavailable; loading on CPU...';
        yield* _startServer(modelPath: modelPath, maxTokens: maxTokens);
        return;
      }
      if (details.isNotEmpty) {
        AppLogger.error('[LocalAI] llama-server startup failed:\n$details');
      }
      throw StateError(
        'Local AI server failed to become ready (model load timed out or the '
        'server exited).${details.isEmpty ? '' : '\n$details'}',
      );
    }

    _loadedModelPath = modelPath;
    _placement =
        report?.finish(
          requestedGpu: !_cpuFallback && nGpuLayers > 0,
          fallback: _cpuFallback,
        ) ??
        const ModelPlacement(ModelDevice.unknown);
    if (Platform.isWindows && _background) {
      _killOnCloseJob.lowerPriority(process.pid);
    }
    _loadedContextSize = maxTokens;
    yield '${_statusPrefix}Ready';
  }

  /// Polls GET /health until it returns {"status":"ok"} or the timeout elapses.
  /// Returns false if the server process exits first or the timeout is hit.
  Future<bool> _waitForHealth(int port, Process process) async {
    final startup = Stopwatch()..start();
    final deadline = DateTime.now().add(const Duration(seconds: 120));
    var processAlive = true;
    unawaited(process.exitCode.then((_) => processAlive = false));

    while (DateTime.now().isBefore(deadline)) {
      if (!processAlive) return false;
      try {
        final request = await _httpClient
            .getUrl(Uri.parse('http://127.0.0.1:$port/health'))
            .timeout(const Duration(seconds: 3));
        request.persistentConnection = false;
        final response = await request.close().timeout(
          const Duration(seconds: 3),
        );
        final body = await response.transform(utf8.decoder).join();
        if (response.statusCode == 200 && body.contains('"status"')) {
          if (body.contains('"ok"')) return true;
        }
      } catch (_) {
        // Server not accepting connections yet; keep polling.
      }
      await Future<void>.delayed(
        Duration(milliseconds: startup.elapsedMilliseconds < 5000 ? 100 : 300),
      );
    }
    return false;
  }

  Future<int> _findFreePort() async {
    final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = socket.port;
    await socket.close();
    return port;
  }

  Future<void> _stopServer() => _serverClosing ??= _terminateServer()
      .whenComplete(() => _serverClosing = null);

  Future<void> _terminateServer() async {
    final process = _serverProcess;
    _serverProcess = null;
    _serverPort = null;
    _loadedModelPath = null;
    _loadedContextSize = null;
    if (process == null) return;
    process.kill(ProcessSignal.sigterm);
    try {
      await process.exitCode.timeout(const Duration(seconds: 5));
    } on TimeoutException {
      process.kill(ProcessSignal.sigkill);
      // Both dedicated and shared servers must release their GPU allocations
      // before another model is allowed to load.
      await process.exitCode.timeout(const Duration(seconds: 5));
    }
  }

  /// Stops the server so Windows releases its lock on the model file. The
  /// next request starts it again.
  @override
  Future<void> releaseModelFiles() {
    _preparation = null;
    _preparationPath = null;
    _preparationTokens = null;
    return _stopServer();
  }

  /// Stops the server process and releases the HTTP client.
  @override
  Future<void> dispose() async {
    _disposed = true;
    await _stopServer();
    _httpClient.close(force: true);
  }
}

/// Prefix used to mark status/progress messages so the bloc can route them to
/// the "thinking" indicator instead of the chat content.
const String _statusPrefix = '[STATUS]';
