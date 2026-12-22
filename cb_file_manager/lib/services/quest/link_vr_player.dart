import 'dart:async';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'link_vr_settings.dart';
import 'link_vr_subtitles.dart';
import 'quest_platform.dart';

/// Numeric fields shared by the command line and the panel bridge.
/// Keep the order in sync with PlaybackSettings::Parse in common.h.
class LinkVrPlayback {
  const LinkVrPlayback({
    required this.volume,
    required this.muted,
    required this.speed,
    required this.loop,
    required this.audioId,
    this.brightness = 1,
    this.contrast = 1,
    this.saturation = 1,
  });

  final double volume, speed, brightness, contrast, saturation;
  final bool muted, loop;
  final String? audioId;

  String encode() => [
    volume.round().clamp(0, 100),
    muted ? 1 : 0,
    (speed * 100).round().clamp(25, 200),
    loop ? 1 : 0,
    (int.tryParse(audioId ?? '') ?? 0).clamp(0, 65535),
    for (final value in [brightness, contrast, saturation])
      ((value - 1) * 100).round().clamp(-100, 100),
  ].join(',');
}

/// How a PC VR playback ended. Values are the exit codes of the app's VR
/// mode (windows/vr_mode/common.h).
enum LinkVrResult {
  ok,
  error,
  noRuntime,
  noHeadset,
  videoFailed,
  graphics,
  badArguments;

  static LinkVrResult fromExitCode(int code) =>
      code >= 0 && code < values.length ? values[code] : error;
}

/// VR mode on Windows: the app starts a second copy of itself with `--vr`,
/// which shows a video in a headset through the active OpenXR runtime, such
/// as Meta Quest Link / Air Link, so the headset sees CB File Hub. This
/// window keeps running, so any source libmpv opens works, including the
/// app's own streaming URLs. See docs/features/13-meta-quest.md.
class LinkVrPlayer {
  LinkVrPlayer._();

  /// Shipped next to the app only by builds that include VR mode.
  static const loaderName = 'openxr_loader.dll';

  /// Marks a VR process as started by the app. Without it, `--vr` opens the
  /// app in the headset instead (a relaunch from Meta Horizon Link's app
  /// list). Must match kStartedByAppVariable in windows/vr_mode/vr_mode.h.
  static const startedByAppEnvironment = {'CB_FILE_HUB_VR_FROM_APP': '1'};

  static bool? _available;
  static Process? _current;

  /// This build has VR mode and an OpenXR runtime is registered.
  static bool get available => _available ??= _detect();

  @visibleForTesting
  static void debugOverride({bool? available}) => _available = available;

  static String get _loaderPath =>
      p.join(p.dirname(Platform.resolvedExecutable), loaderName);

  static bool _detect() {
    if (kIsWeb || !Platform.isWindows) return false;
    try {
      return File(_loaderPath).existsSync() && hasOpenXrRuntime();
    } catch (e) {
      debugPrint('LinkVrPlayer: detection failed: $e');
      return false;
    }
  }

  /// The OpenXR loader finds a runtime through `XR_RUNTIME_JSON` or the
  /// `ActiveRuntime` value that Meta Horizon Link (or SteamVR) registers.
  static bool hasOpenXrRuntime() {
    final override = Platform.environment['XR_RUNTIME_JSON'];
    if (override != null && override.trim().isNotEmpty) return true;
    final advapi = DynamicLibrary.open('advapi32.dll');
    final getValue = advapi
        .lookupFunction<
          Int32 Function(
            IntPtr,
            Pointer<Utf16>,
            Pointer<Utf16>,
            Uint32,
            Pointer<Uint32>,
            Pointer<Void>,
            Pointer<Uint32>,
          ),
          int Function(
            int,
            Pointer<Utf16>,
            Pointer<Utf16>,
            int,
            Pointer<Uint32>,
            Pointer<Void>,
            Pointer<Uint32>,
          )
        >('RegGetValueW');
    const hkeyLocalMachine = -0x7ffffffe; // (HKEY)(LONG)0x80000002
    const rrfRtRegSz = 0x2;
    final key = r'SOFTWARE\Khronos\OpenXR\1'.toNativeUtf16();
    final value = 'ActiveRuntime'.toNativeUtf16();
    final size = calloc<Uint32>();
    try {
      final status = getValue(
        hkeyLocalMachine,
        key,
        value,
        rrfRtRegSz,
        nullptr,
        nullptr,
        size,
      );
      return status == 0 && size.value > 2;
    } finally {
      calloc.free(key);
      calloc.free(value);
      calloc.free(size);
    }
  }

  /// Command line for VR mode, after `--vr`.
  static List<String> arguments({
    required String source,
    required QuestVrLayout layout,
    Duration position = Duration.zero,
    String? title,
    String? waitingText,
    String? playingText,
    String? logPath,
    bool detectStereo = false,
    LinkVrPlayback? playback,
  }) => [
    '--source',
    source,
    '--projection',
    '${layout.projection.index}',
    '--stereo',
    '${layout.stereo.index}',
    '--position-ms',
    '${position.inMilliseconds < 0 ? 0 : position.inMilliseconds}',
    if (title != null && title.isNotEmpty) ...['--title', title],
    if (waitingText != null) ...['--text-waiting', waitingText],
    if (playingText != null) ...['--text-playing', playingText],
    if (logPath != null) ...['--log', logPath],
    if (detectStereo) ...['--detect-stereo', '1'],
    if (playback != null) ...['--playback', playback.encode()],
  ];

  /// Starts VR mode, replacing a VR process this app started earlier. Completes
  /// with how playback ended, or null when a later [play] replaced it;
  /// throws if the process cannot start.
  static Future<LinkVrResult?> play({
    required String source,
    required QuestVrLayout layout,
    Duration position = Duration.zero,
    String? title,
    String? waitingText,
    String? playingText,
    LinkVrPlayback? playback,
    ValueChanged<Duration>? onReturn,
    bool detectStereo = false,
    LinkVrVideoMode? initialMode,
  }) async {
    _current?.kill();
    _current = null;
    final settings = await LinkVrSettings.load();
    LinkVrCaptionServer? captions;
    try {
      captions = await LinkVrCaptionServer.start(
        source,
        onReturn: onReturn,
        initialMode: initialMode,
      );
    } on SocketException catch (error) {
      debugPrint('VR subtitle bridge unavailable $error');
    }
    try {
      final process = await Process.start(Platform.resolvedExecutable, [
        '--vr',
        if (captions != null) ...[
          '--bridge',
          captions.port.toString(),
          '--token',
          captions.token,
        ],
        '--environment',
        '${settings.environment.index}',
        ...arguments(
          source: source,
          layout: layout,
          position: position,
          title: title,
          waitingText: waitingText,
          playingText: playingText,
          playback: playback,
          detectStereo: detectStereo,
          logPath: p.join(Directory.systemTemp.path, 'cb_file_hub_vr.log'),
        ),
      ], environment: startedByAppEnvironment);
      _current = process;
      unawaited(process.stdout.drain<void>());
      unawaited(process.stderr.drain<void>());
      final code = await process.exitCode;
      if (!identical(_current, process)) return null;
      _current = null;
      final result = LinkVrResult.fromExitCode(code);
      if (result != LinkVrResult.ok) {
        debugPrint('LinkVrPlayer: VR mode exited with $code ($result)');
      }
      return result;
    } finally {
      captions?.close();
    }
  }
}
