import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Whether Xcode's simulator tools answered.
enum SimulatorStatus {
  ready,

  /// No Xcode: `xcrun simctl` is missing (Command Line Tools only).
  notInstalled,
  failed,
}

enum SimulatorItemKind { runtime, device }

/// Why a runtime or simulator is offered, and whether it starts checked.
enum SimulatorReason {
  /// A runtime image macOS marks unusable: nothing can boot from it.
  unusableRuntime,

  /// A runtime the installed Xcode does not list: kept for another Xcode,
  /// or left behind by an update.
  unsupportedRuntime,

  /// A runtime the installed Xcode uses. Xcode downloads it again (several
  /// GB) when it is needed.
  installedRuntime,

  /// A simulator whose runtime is gone: it can never boot again.
  orphanDevice,

  /// A simulator the installed Xcode cannot run, while its runtime image is
  /// still on disk.
  unsupportedDevice;

  bool get selectedByDefault => this == unusableRuntime || this == orphanDevice;
}

/// One runtime image or one simulator `simctl` can delete.
class SimulatorItem {
  final SimulatorItemKind kind;

  /// The runtime image's identifier, or the simulator's UDID.
  final String id;

  /// The simulator's name; for a runtime, its platform and version.
  final String name;

  /// The runtime's build, or the simulator's runtime (`iOS 27.0`).
  final String detail;

  /// The runtime image's size, or the simulator's data folder.
  final int bytes;
  final SimulatorReason reason;
  final DateTime? lastUsedAt;

  /// Why macOS refuses the runtime, when it is unusable.
  final String? message;

  /// The runtime image's asset on disk. Two images can share one (an
  /// unusable copy of a working runtime): deleting either then keeps it.
  final String? assetPath;

  const SimulatorItem({
    required this.kind,
    required this.id,
    required this.name,
    required this.detail,
    required this.bytes,
    required this.reason,
    this.lastUsedAt,
    this.message,
    this.assetPath,
  });

  String get key => '${kind.name}:$id';
}

class SimulatorReport {
  final SimulatorStatus status;

  /// Largest first: runtimes, then simulators.
  final List<SimulatorItem> items;

  /// Every simulator's data, deletable or not.
  final int deviceBytes;
  final String? message;

  /// Asset path → identifiers of every runtime image on it.
  final Map<String, Set<String>> assetImages;

  const SimulatorReport({
    required this.status,
    this.items = const [],
    this.deviceBytes = 0,
    this.message,
    this.assetImages = const {},
  });

  bool get isReady => status == SimulatorStatus.ready;

  int bytesOf(Iterable<String> keys) {
    final wanted = keys.toSet();
    return items
        .where((item) => wanted.contains(item.key))
        .fold<int>(0, (sum, item) => sum + item.bytes);
  }

  /// From `xcrun simctl list -j devices runtimes` ([list]) and `xcrun simctl
  /// runtime list -j` ([images]). Booted simulators, and runtimes one of
  /// them uses, are never offered.
  static SimulatorReport parse(String list, String images) {
    final listed = jsonDecode(list) as Map<String, dynamic>;
    final imageMap = images.trim().isEmpty
        ? const <String, dynamic>{}
        : jsonDecode(images) as Map<String, dynamic>;

    // Runtimes the installed Xcode can run.
    final usable = <String>{
      for (final runtime in (listed['runtimes'] as List? ?? const []))
        if (runtime is Map && runtime['isAvailable'] == true)
          '${runtime['identifier']}',
    };
    final devices = (listed['devices'] as Map?)?.cast<String, dynamic>() ?? {};
    final booted = <String>{
      for (final MapEntry(key: runtime, value: list) in devices.entries)
        for (final device in (list as List? ?? const []))
          if (device is Map && device['state'] != 'Shutdown') runtime,
    };

    final assetImages = <String, Set<String>>{};
    for (final image in imageMap.values) {
      if (image is Map && image['path'] is String) {
        (assetImages[image['path'] as String] ??= {}).add(
          '${image['identifier']}',
        );
      }
    }
    final runtimeItems = <SimulatorItem>[];
    final onDisk = <String>{...usable};
    for (final image in imageMap.values) {
      if (image is! Map) continue;
      final assetPath = image['path'] is String
          ? image['path'] as String
          : null;
      // Its asset stays for the other image: deleting it frees nothing.
      final shared = (assetImages[assetPath]?.length ?? 0) > 1;
      final runtimeId = '${image['runtimeIdentifier'] ?? ''}';
      final unusable = image['state'] == 'Unusable';
      if (!unusable) onDisk.add(runtimeId);
      if (image['deletable'] == false || booted.contains(runtimeId)) continue;
      final version = '${image['version'] ?? ''}';
      runtimeItems.add(
        SimulatorItem(
          kind: SimulatorItemKind.runtime,
          id: '${image['identifier']}',
          name: '${platformOf(runtimeId)} $version'.trim(),
          detail: '${image['build'] ?? ''}',
          bytes: shared ? 0 : _int(image['sizeBytes']),
          reason: unusable
              ? SimulatorReason.unusableRuntime
              : usable.contains(runtimeId)
              ? SimulatorReason.installedRuntime
              : SimulatorReason.unsupportedRuntime,
          lastUsedAt: DateTime.tryParse('${image['lastUsedAt'] ?? ''}'),
          message: unusable && image['unusableErrorMessage'] is String
              ? image['unusableErrorMessage'] as String
              : null,
          assetPath: assetPath,
        ),
      );
    }

    var deviceBytes = 0;
    final deviceItems = <SimulatorItem>[];
    for (final MapEntry(key: runtime, value: list) in devices.entries) {
      for (final device in (list as List? ?? const [])) {
        if (device is! Map) continue;
        final bytes = _int(device['dataPathSize']);
        deviceBytes += bytes;
        if (device['isAvailable'] == true || device['state'] != 'Shutdown') {
          continue;
        }
        deviceItems.add(
          SimulatorItem(
            kind: SimulatorItemKind.device,
            id: '${device['udid']}',
            name: '${device['name'] ?? device['udid']}',
            detail: runtimeName(runtime),
            bytes: bytes,
            reason: onDisk.contains(runtime)
                ? SimulatorReason.unsupportedDevice
                : SimulatorReason.orphanDevice,
          ),
        );
      }
    }
    int bySize(SimulatorItem a, SimulatorItem b) => b.bytes.compareTo(a.bytes);
    return SimulatorReport(
      status: SimulatorStatus.ready,
      items: [...runtimeItems..sort(bySize), ...deviceItems..sort(bySize)],
      deviceBytes: deviceBytes,
      assetImages: assetImages,
    );
  }

  /// `com.apple.CoreSimulator.SimRuntime.iOS-27-0` → `iOS`.
  static String platformOf(String runtimeId) =>
      runtimeId.split('.').last.split('-').first;

  /// `com.apple.CoreSimulator.SimRuntime.iOS-27-0` → `iOS 27.0`.
  static String runtimeName(String runtimeId) {
    final parts = runtimeId.split('.').last.split('-');
    if (parts.length < 2) return parts.first;
    return '${parts.first} ${parts.skip(1).join('.')}';
  }

  static int _int(Object? value) => switch (value) {
    final int number => number,
    final num number => number.toInt(),
    _ => int.tryParse('$value') ?? 0,
  };
}

/// What [SimulatorTool.delete] did.
class SimulatorCleanResult {
  /// Keys of the items `simctl` deleted.
  final Set<String> deleted;
  final List<String> errors;

  const SimulatorCleanResult({required this.deleted, required this.errors});
}

/// Reads and deletes simulator runtimes and simulators through `xcrun
/// simctl`, as Xcode's own Components settings do: never by moving their
/// files, which CoreSimulator owns.
class SimulatorTool {
  final Future<ProcessResult> Function(List<String> args, Duration timeout)
  _run;

  SimulatorTool({
    Future<ProcessResult> Function(List<String> args, Duration timeout)? run,
  }) : _run = run ?? _defaultRun;

  static const _listTimeout = Duration(seconds: 30);

  /// Deleting a runtime unmounts its image first.
  static const _deleteTimeout = Duration(minutes: 5);

  static Future<ProcessResult> _defaultRun(
    List<String> args,
    Duration timeout,
  ) => Process.run('/usr/bin/xcrun', ['simctl', ...args]).timeout(timeout);

  Future<SimulatorReport> load() async {
    try {
      final list = await _run([
        'list',
        '-j',
        'devices',
        'runtimes',
      ], _listTimeout);
      if (list.exitCode != 0) return _failure(list);
      final images = await _run(['runtime', 'list', '-j'], _listTimeout);
      return SimulatorReport.parse(
        '${list.stdout}',
        images.exitCode == 0 ? '${images.stdout}' : '',
      );
    } on ProcessException {
      return const SimulatorReport(status: SimulatorStatus.notInstalled);
    } on TimeoutException {
      return const SimulatorReport(
        status: SimulatorStatus.failed,
        message: 'simctl did not answer.',
      );
    } catch (error) {
      // An output shape this version does not know.
      return SimulatorReport(status: SimulatorStatus.failed, message: '$error');
    }
  }

  static SimulatorReport _failure(ProcessResult result) {
    final error = '${result.stderr}'.trim();
    // `xcrun: error: unable to find utility "simctl"` without Xcode.
    if (error.contains('unable to find utility') ||
        error.contains('xcode-select')) {
      return const SimulatorReport(status: SimulatorStatus.notInstalled);
    }
    return SimulatorReport(status: SimulatorStatus.failed, message: error);
  }

  /// Deletes those of [keys] that a fresh read still offers, so a simulator
  /// booted meanwhile is left alone. Simulators go in one call, runtimes one
  /// at a time.
  Future<SimulatorCleanResult> delete(Set<String> keys) async {
    final fresh = await load();
    if (!fresh.isReady) {
      return SimulatorCleanResult(
        deleted: const {},
        errors: [fresh.message ?? 'simctl is not available.'],
      );
    }
    final items = fresh.items.where((item) => keys.contains(item.key));
    final deleted = <String>{};
    final errors = <String>[];
    Future<void> run(List<String> args, Iterable<SimulatorItem> done) async {
      try {
        final result = await _run(args, _deleteTimeout);
        if (result.exitCode == 0) {
          deleted.addAll(done.map((item) => item.key));
        } else {
          errors.add('${result.stderr}'.trim());
        }
      } on TimeoutException {
        errors.add('simctl ${args.first} did not finish.');
      } on ProcessException catch (error) {
        errors.add(error.message);
      }
    }

    final devices = [
      for (final item in items)
        if (item.kind == SimulatorItemKind.device) item,
    ];
    if (devices.isNotEmpty) {
      await run(['delete', for (final device in devices) device.id], devices);
    }
    final gone = <String>{};
    for (final runtime in items) {
      if (runtime.kind != SimulatorItemKind.runtime) continue;
      // Another image still on disk uses the asset: keep it for that one.
      final others = {...?fresh.assetImages[runtime.assetPath]}
        ..remove(runtime.id)
        ..removeAll(gone);
      await run(
        [
          'runtime',
          'delete',
          runtime.id,
          if (others.isNotEmpty) '--keep-asset',
        ],
        [runtime],
      );
      if (deleted.contains(runtime.key)) gone.add(runtime.id);
    }
    return SimulatorCleanResult(deleted: deleted, errors: errors);
  }
}
