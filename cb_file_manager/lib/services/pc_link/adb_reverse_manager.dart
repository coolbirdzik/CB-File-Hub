import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

/// An adb device line: `<serial> <state> [key:value ...]`.
@immutable
class AdbDevice {
  const AdbDevice({required this.serial, required this.state, this.model});

  final String serial;

  /// `device` when usable; `unauthorized` until the headset allows USB
  /// debugging; `offline` while it reconnects.
  final String state;

  /// `Quest_3` style model from `adb devices -l`, with underscores as spaces.
  final String? model;

  bool get isReady => state == 'device';

  @override
  bool operator ==(Object other) =>
      other is AdbDevice &&
      other.serial == serial &&
      other.state == state &&
      other.model == model;

  @override
  int get hashCode => Object.hash(serial, state, model);
}

/// Parses `adb devices -l`.
List<AdbDevice> parseAdbDevices(String output) {
  final devices = <AdbDevice>[];
  for (final raw in const LineSplitter().convert(output)) {
    final line = raw.trim();
    if (line.isEmpty ||
        line.startsWith('List of devices') ||
        line.startsWith('*')) {
      continue;
    }
    final parts = line.split(RegExp(r'\s+'));
    if (parts.length < 2) continue;
    String? model;
    for (final part in parts.skip(2)) {
      if (part.startsWith('model:')) {
        model = part.substring('model:'.length).replaceAll('_', ' ');
      }
    }
    devices.add(AdbDevice(serial: parts[0], state: parts[1], model: model));
  }
  return devices;
}

/// The state shown in Settings.
@immutable
class AdbLinkStatus {
  const AdbLinkStatus({
    this.adbPath,
    this.searched = false,
    this.devices = const [],
    this.linked = const {},
    this.error,
  });

  /// Null when adb was not found (or not looked for yet).
  final String? adbPath;
  final bool searched;
  final List<AdbDevice> devices;

  /// Serials whose `adb reverse` is in place.
  final Set<String> linked;
  final String? error;

  AdbLinkStatus copyWith({
    List<AdbDevice>? devices,
    Set<String>? linked,
    String? error,
    bool clearError = false,
  }) => AdbLinkStatus(
    adbPath: adbPath,
    searched: searched,
    devices: devices ?? this.devices,
    linked: linked ?? this.linked,
    error: clearError ? null : (error ?? this.error),
  );
}

typedef AdbRunner =
    Future<ProcessResult> Function(String executable, List<String> arguments);

/// Keeps `adb reverse tcp:<devicePort> tcp:<hostPort>` in place on every
/// connected Android device, so an app on the headset reaches the PC's
/// loopback server over the USB cable.
///
/// A reverse lasts only while the device stays connected and the adb server
/// keeps running, so each poll re-checks it and re-adds it when it is gone.
class AdbReverseManager {
  AdbReverseManager({
    required this.devicePort,
    required this.hostPort,
    AdbRunner? runner,
    Future<String?> Function()? locate,
    this.pollInterval = const Duration(seconds: 3),
  }) : _run = runner ?? _runWithTimeout,
       _locate = locate ?? locateAdb;

  final int devicePort;
  final int hostPort;
  final Duration pollInterval;
  final AdbRunner _run;
  final Future<String?> Function() _locate;

  final ValueNotifier<AdbLinkStatus> status = ValueNotifier(
    const AdbLinkStatus(),
  );

  Timer? _timer;
  bool _polling = false;
  int _pollCount = 0;
  String? _adb;

  String get _mapping => 'tcp:$devicePort tcp:$hostPort';

  Future<void> start() async {
    if (_timer != null) return;
    _adb = await _locate();
    status.value = AdbLinkStatus(adbPath: _adb, searched: true);
    if (_adb == null) return;
    _timer = Timer.periodic(pollInterval, (_) => unawaited(poll()));
    await poll();
  }

  /// Removes the reverses this manager added.
  Future<void> stop() async {
    _timer?.cancel();
    _timer = null;
    final adb = _adb;
    final linked = status.value.linked;
    if (adb != null) {
      for (final serial in linked) {
        try {
          await _run(adb, [
            '-s',
            serial,
            'reverse',
            '--remove',
            'tcp:$devicePort',
          ]);
        } catch (_) {
          // The device may already be gone.
        }
      }
    }
    status.value = AdbLinkStatus(adbPath: adb, searched: status.value.searched);
  }

  /// Looks for devices once. Public for tests and the Settings refresh.
  Future<void> poll() async {
    final adb = _adb;
    if (adb == null || _polling) return;
    _polling = true;
    try {
      final listed = await _run(adb, ['devices', '-l']);
      if (listed.exitCode != 0) {
        status.value = status.value.copyWith(
          devices: const [],
          linked: const {},
          error: '${listed.stderr}'.trim(),
        );
        return;
      }
      final devices = parseAdbDevices('${listed.stdout}');
      final previous = status.value.linked;
      final linked = <String>{};
      // A full check on every device each 5th poll catches a reverse dropped
      // by an adb server restart while the device stayed listed.
      final recheck = _pollCount++ % 5 == 0;
      for (final device in devices.where((d) => d.isReady)) {
        if (previous.contains(device.serial) && !recheck) {
          linked.add(device.serial);
          continue;
        }
        if (await _ensureReverse(adb, device.serial)) {
          linked.add(device.serial);
        }
      }
      status.value = status.value.copyWith(
        devices: devices,
        linked: linked,
        clearError: true,
      );
    } catch (error) {
      status.value = status.value.copyWith(error: '$error');
    } finally {
      _polling = false;
    }
  }

  Future<bool> _ensureReverse(String adb, String serial) async {
    final list = await _run(adb, ['-s', serial, 'reverse', '--list']);
    // Lines read `<transport> tcp:<device> tcp:<host>`. Compare the ports
    // exactly: a substring match would take tcp:51234 for tcp:5123.
    final linked =
        list.exitCode == 0 &&
        const LineSplitter()
            .convert('${list.stdout}')
            .any((line) => line.trim().endsWith(' $_mapping'));
    if (linked) return true;
    final added = await _run(adb, [
      '-s',
      serial,
      'reverse',
      'tcp:$devicePort',
      'tcp:$hostPort',
    ]);
    return added.exitCode == 0;
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
    status.dispose();
  }

  static Future<ProcessResult> _runWithTimeout(
    String executable,
    List<String> arguments,
  ) async {
    final process = await Process.start(executable, arguments);
    final stdout = process.stdout.transform(utf8.decoder).join();
    final stderr = process.stderr.transform(utf8.decoder).join();
    final exitCode = await process.exitCode.timeout(
      const Duration(seconds: 15),
      onTimeout: () {
        process.kill();
        return -1;
      },
    );
    return ProcessResult(process.pid, exitCode, await stdout, await stderr);
  }
}

/// Finds adb: the Android SDK named by `ANDROID_HOME` / `ANDROID_SDK_ROOT`,
/// the SDK's default install folder, then `PATH`.
Future<String?> locateAdb({
  Map<String, String>? environment,
  Future<bool> Function(String path)? exists,
}) async {
  final env = environment ?? Platform.environment;
  final fileExists = exists ?? (path) => File(path).exists();
  final windows = Platform.isWindows;
  final exe = windows ? 'adb.exe' : 'adb';
  final home = env[windows ? 'USERPROFILE' : 'HOME'];
  final candidates = <String>[
    for (final key in const ['ANDROID_HOME', 'ANDROID_SDK_ROOT'])
      if (env[key] case final sdk? when sdk.isNotEmpty)
        p.join(sdk, 'platform-tools', exe),
    if (windows && env['LOCALAPPDATA'] != null)
      p.join(env['LOCALAPPDATA']!, 'Android', 'Sdk', 'platform-tools', exe),
    if (Platform.isMacOS && home != null)
      p.join(home, 'Library', 'Android', 'sdk', 'platform-tools', exe),
    if (Platform.isLinux && home != null)
      p.join(home, 'Android', 'Sdk', 'platform-tools', exe),
    for (final dir in (env['PATH'] ?? env['Path'] ?? '').split(
      windows ? ';' : ':',
    ))
      if (dir.trim().isNotEmpty) p.join(dir.trim(), exe),
  ];
  for (final candidate in candidates) {
    if (await fileExists(candidate)) return candidate;
  }
  return null;
}
