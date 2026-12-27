import 'dart:convert';
import 'dart:io';

import 'windows_engine_host.dart';

import 'package:cb_file_manager/services/windowing/window_startup_payload.dart';
import 'package:cb_file_manager/utils/app_logger.dart';
import 'package:flutter/foundation.dart';

typedef VideoWindowProcessLauncher =
    Future<void> Function({
      required String executable,
      required List<String> arguments,
      required Map<String, String> environment,
      required String workingDirectory,
    });

typedef VideoWindowReuseRequester = Future<bool> Function(String filePath);

/// Ordinary opens share a desktop player over loopback IPC. Explicit new
/// windows run independently and never replace the shared player's endpoint.
class VideoWindowService {
  static const String envFlagKey = 'CB_VIDEO_WINDOW';
  static const String envIndependentKey = 'CB_VIDEO_WINDOW_INDEPENDENT';
  static const String envArgsKey = 'CB_VIDEO_WINDOW_ARGS';
  static const String envInitiallyMaximizedKey =
      'CB_VIDEO_WINDOW_INITIALLY_MAXIMIZED';

  /// Native handle of the launching window. The Windows runner creates the
  /// player over it, on its monitor (see windows/runner/main.cpp).
  static const String envParentWindowKey = 'CB_VIDEO_WINDOW_PARENT_HWND';

  static VideoWindowProcessLauncher _processLauncher = _launchDetachedProcess;
  static VideoWindowReuseRequester _reuseRequester = _playInExistingWindow;

  static bool get isSupported =>
      Platform.isWindows || Platform.isLinux || Platform.isMacOS;

  /// The player publishes its ephemeral loopback port here. A fixed port is
  /// unsuitable because Windows can reserve arbitrary chunks of port space.
  static File get _portFile => File(
    '${Directory.systemTemp.path}${Platform.pathSeparator}cb_file_hub_video_window.port',
  );

  static ServerSocket? _server;
  static int? _ownedPort;

  /// Reuses the current player window, or starts it for [filePath].
  ///
  /// A new player opens over [parentWindowId] (a window_manager id) and is
  /// maximized when [initiallyMaximized]; a reused player keeps its placement.
  static Future<bool> openVideoWindow(
    String filePath, {
    bool initiallyMaximized = false,
    int? parentWindowId,
    bool reuseExisting = true,
  }) async {
    if (!isSupported || filePath.trim().isEmpty) return false;

    if (reuseExisting && await _reuseRequester(filePath)) return true;

    try {
      final executable = Platform.resolvedExecutable;
      final workingDir = File(executable).parent.path;

      final env = WindowsEngineHost.newWindowEnvironment();
      env[envFlagKey] = '1';
      if (!reuseExisting) env[envIndependentKey] = '1';
      env[envArgsKey] = jsonEncode(<String, dynamic>{'path': filePath});
      env[envInitiallyMaximizedKey] = initiallyMaximized ? '1' : '0';
      if (parentWindowId != null) {
        env[envParentWindowKey] = '$parentWindowId';
      } else {
        env.remove(envParentWindowKey);
      }
      // A player window must never inherit the parent's tab/window payload.
      env.remove('CB_STARTUP_TABS');
      env.remove('CB_PIP_MODE');
      env.remove('CB_PIP_ARGS');
      // Boot on the lightweight secondary-window path.
      env[WindowStartupPayload.envSecondaryWindowKey] = '1';
      env[WindowStartupPayload.envStartHiddenKey] = '0';
      env[WindowStartupPayload.envWindowRoleKey] = 'video';
      env[WindowStartupPayload.envStartDraggingKey] = '0';
      env.remove(WindowStartupPayload.envWindowPositionXKey);
      env.remove(WindowStartupPayload.envWindowPositionYKey);

      final lowerExecutable = executable.toLowerCase();
      final isDartRuntime =
          lowerExecutable.endsWith(r'\dart.exe') ||
          lowerExecutable.endsWith('/dart');
      final launchArgs = isDartRuntime
          ? Platform.executableArguments
                .where((argument) {
                  final lower = argument.toLowerCase();
                  return !(lower.startsWith('--vm-service') ||
                      lower.startsWith('--observatory-port') ||
                      lower.startsWith('--dds-port') ||
                      lower.startsWith('--devtools-server-address'));
                })
                .toList(growable: false)
          : const <String>[];

      await _processLauncher(
        executable: executable,
        arguments: launchArgs,
        environment: env,
        workingDirectory: workingDir,
      );
      return true;
    } catch (error, stackTrace) {
      AppLogger.warning(
        'Failed to open the video player window.',
        error: error,
        stackTrace: stackTrace,
      );
      return false;
    }
  }

  /// Sends [filePath] to a player process that is already listening.
  ///
  /// This is public so an OS file-association launch can reuse the existing
  /// player and immediately terminate its otherwise redundant process.
  static Future<bool> tryPlayInExistingWindow(String filePath) {
    if (!isSupported || filePath.trim().isEmpty) {
      return Future<bool>.value(false);
    }
    return _playInExistingWindow(filePath);
  }

  static Future<void> _launchDetachedProcess({
    required String executable,
    required List<String> arguments,
    required Map<String, String> environment,
    required String workingDirectory,
  }) async {
    if (Platform.isWindows) {
      // Its own process: a playing video must not share ANGLE with the
      // browser windows (see WindowsEngineHost.startWindowProcess).
      await WindowsEngineHost.startWindowProcess(environment);
      return;
    }
    await Process.start(
      executable,
      arguments,
      environment: environment,
      workingDirectory: workingDirectory,
      mode: ProcessStartMode.detached,
    );
  }

  static Future<int?> _readPublishedPort() async {
    try {
      if (!await _portFile.exists()) return null;
      final port = int.tryParse((await _portFile.readAsString()).trim());
      if (port == null || port <= 0 || port > 65535) return null;
      return port;
    } catch (_) {
      return null;
    }
  }

  static Future<bool> _playInExistingWindow(String filePath) async {
    final port = await _readPublishedPort();
    if (port == null) return false;

    Socket? socket;
    try {
      // The OS accepts on a live player's socket even while its UI isolate is
      // busy, so this only has to cover loopback latency. Windows retries a
      // connect to a dead port for ~2s, so a stale port file costs exactly
      // this timeout before the player can be spawned.
      socket = await Socket.connect(
        InternetAddress.loopbackIPv4,
        port,
        timeout: const Duration(milliseconds: 200),
      );
      socket.write(
        '${jsonEncode(<String, dynamic>{'type': 'play', 'path': filePath})}\n',
      );
      await socket.flush();

      final reply = await socket
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .first
          .timeout(const Duration(seconds: 2));
      final decoded = jsonDecode(reply);
      final reused = decoded is Map && decoded['type'] == 'ok';
      AppLogger.info(
        'Video window: reuse on port $port -> ${reused ? 'ok' : 'refused'}',
      );
      return reused;
    } catch (error) {
      AppLogger.info('Video window: port $port unreachable ($error).');
      // The player may have been closed before Flutter could run widget
      // disposal. Remove only the port file we just proved unreachable; the
      // next open can then spawn immediately without retrying stale IPC.
      try {
        if (await _portFile.exists() &&
            (await _portFile.readAsString()).trim() == '$port') {
          await _portFile.delete();
        }
      } catch (_) {}
      return false;
    } finally {
      socket?.destroy();
    }
  }

  /// Starts the IPC endpoint owned by the dedicated player process.
  static Future<void> startPlayerIpcServer(
    void Function(String filePath) onPlay,
  ) async {
    if (!isSupported || _server != null) return;
    if (WindowsEngineHost.environment[envIndependentKey] == '1') return;
    try {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      _server = server;
      _ownedPort = server.port;
      await _portFile.writeAsString('${server.port}', flush: true);
      AppLogger.info('Video window: listening on port ${server.port}');
      server.listen((socket) {
        socket
            .cast<List<int>>()
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .listen(
              (line) {
                if (line.trim().isEmpty) return;
                try {
                  final decoded = jsonDecode(line);
                  if (decoded is Map &&
                      decoded['type'] == 'play' &&
                      decoded['path'] is String &&
                      (decoded['path'] as String).trim().isNotEmpty) {
                    onPlay(decoded['path'] as String);
                    socket.write(
                      '${jsonEncode(<String, dynamic>{'type': 'ok'})}\n',
                    );
                    return;
                  }
                } catch (_) {}
                socket.write(
                  '${jsonEncode(<String, dynamic>{'type': 'error'})}\n',
                );
              },
              onDone: socket.destroy,
              onError: (_) => socket.destroy(),
            );
      });
    } catch (error) {
      AppLogger.warning('Video player window IPC unavailable: $error');
    }
  }

  static Future<void> stopPlayerIpcServer() async {
    final ownedPort = _ownedPort;
    _ownedPort = null;
    final server = _server;
    _server = null;
    try {
      await server?.close();
    } catch (_) {}
    try {
      if (ownedPort != null &&
          await _portFile.exists() &&
          (await _portFile.readAsString()).trim() == '$ownedPort') {
        await _portFile.delete();
      }
    } catch (_) {}
  }

  /// Ends the dedicated player process.
  ///
  /// Exiting skips widget disposal, so the IPC endpoint and its port file are
  /// released here first; otherwise the next open waits on a dead port.
  static Future<void> closePlayerWindow() async {
    await stopPlayerIpcServer().timeout(
      const Duration(milliseconds: 500),
      onTimeout: () {},
    );
    await WindowsEngineHost.closeOrExit();
  }

  @visibleForTesting
  static set processLauncherForTesting(VideoWindowProcessLauncher launcher) {
    _processLauncher = launcher;
  }

  @visibleForTesting
  static set reuseRequesterForTesting(VideoWindowReuseRequester requester) {
    _reuseRequester = requester;
  }

  @visibleForTesting
  static void resetForTesting() {
    _processLauncher = _launchDetachedProcess;
    _reuseRequester = _playInExistingWindow;
  }

  /// Video path this process was started with, or null for a normal window.
  static String? startupVideoPath() {
    if (!isSupported || WindowsEngineHost.environment[envFlagKey] != '1') {
      return null;
    }
    final raw = WindowsEngineHost.environment[envArgsKey];
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        final path = decoded['path'];
        if (path is String && path.trim().isNotEmpty) return path;
      }
    } catch (_) {}
    return null;
  }

  static bool startupInitiallyMaximized() {
    return isSupported &&
        WindowsEngineHost.environment[envInitiallyMaximizedKey] == '1';
  }

  /// Whether the Windows runner already created this process's window in
  /// place: over its parent and maximized as requested (see
  /// windows/runner/main.cpp). File-association launches are not placed.
  static bool startupPlacedByRunner() {
    final env = WindowsEngineHost.environment;
    // A PiP window spawned from the player inherits the player's role.
    return Platform.isWindows &&
        env[WindowStartupPayload.envWindowRoleKey] == 'video' &&
        env['CB_PIP_MODE'] != '1';
  }
}
