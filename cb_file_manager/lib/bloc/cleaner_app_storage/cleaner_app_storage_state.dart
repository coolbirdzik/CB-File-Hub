import 'package:equatable/equatable.dart';

import '../../services/disk_cleaner/app_storage/app_space_models.dart';
import '../../services/disk_cleaner/docker/docker_storage.dart';
import '../../services/disk_cleaner/editor_storage/editor_storage_models.dart';
import '../../services/disk_cleaner/xcode/simulator_storage.dart';

enum CleanerAppStorageStatus { idle, scanning, ready, failure }

class CleanerAppStorageState extends Equatable {
  final CleanerAppStorageStatus status;

  /// The latest report: partial while app bundles are still measured.
  final AppSpaceReport? report;

  /// Folders sized so far, of [total].
  final int done;
  final int total;

  /// [AppCleanGroup.id]s that are checked.
  final Set<String> selectedGroups;

  /// Targets unchecked inside a checked group.
  final Set<String> excludedTargets;

  /// Group ids the user has seen, so a later report keeps their choices and
  /// only checks groups that are new.
  final Set<String> knownGroups;

  /// Targets handed to a running clean.
  final Set<String> pendingPaths;
  final String? errorMessage;

  /// Only this app is listed, opened (from the Apps page).
  final String? focusedAppId;

  /// Docker prunes that are checked.
  final Set<DockerCleanKind> dockerSelected;

  /// [DockerReport.excludedKey]s: items unchecked inside a checked prune.
  final Set<String> dockerExcluded;

  /// The prune running now, while Docker is cleaned.
  final DockerCleanKind? dockerStep;

  /// Bytes the last Docker clean freed, by Docker's count.
  final int? dockerFreed;
  final String? dockerError;

  /// [SimulatorItem.key]s that are checked.
  final Set<String> simulatorSelected;

  /// `simctl` is deleting the checked runtimes and simulators.
  final bool isCleaningSimulators;

  /// Bytes the last simulator clean freed, by `simctl`'s sizes.
  final int? simulatorFreed;
  final String? simulatorError;

  const CleanerAppStorageState({
    this.status = CleanerAppStorageStatus.idle,
    this.report,
    this.done = 0,
    this.total = 0,
    this.selectedGroups = const {},
    this.excludedTargets = const {},
    this.knownGroups = const {},
    this.pendingPaths = const {},
    this.errorMessage,
    this.focusedAppId,
    this.dockerSelected = const {},
    this.dockerExcluded = const {},
    this.dockerStep,
    this.dockerFreed,
    this.dockerError,
    this.simulatorSelected = const {},
    this.isCleaningSimulators = false,
    this.simulatorFreed,
    this.simulatorError,
  });

  /// Checked runtimes and simulators that the latest read still offers.
  Set<String> get selectedSimulators {
    final offered = {
      for (final item in report?.simulators?.items ?? const <SimulatorItem>[])
        item.key,
    };
    return simulatorSelected.intersection(offered);
  }

  int get simulatorSelectedBytes =>
      report?.simulators?.bytesOf(selectedSimulators) ?? 0;

  bool get isCleaningDocker => dockerStep != null;

  DockerCleanPlan get dockerPlan =>
      report?.docker?.plan(dockerSelected, dockerExcluded) ??
      const DockerCleanPlan();

  bool isDockerItemSelected(DockerCleanKind kind, DockerItem item) =>
      dockerSelected.contains(kind) &&
      !dockerExcluded.contains(DockerReport.excludedKey(kind, item));

  /// True when all of [kind] is checked, false when none, null when some.
  bool? dockerSelection(DockerCleanKind kind) {
    final items = report?.docker?.itemsOf(kind) ?? const <DockerItem>[];
    if (items.isEmpty) return dockerSelected.contains(kind);
    final checked = items.where((i) => isDockerItemSelected(kind, i)).length;
    if (checked == 0) return false;
    return checked == items.length ? true : null;
  }

  /// What the checked Docker items free, by Docker's estimate for whole
  /// prunes. Unused images include the untagged ones.
  int get dockerSelectedBytes {
    final docker = report?.docker;
    if (docker == null || !docker.isReady) return 0;
    final plan = dockerPlan;
    return [
      for (final kind in plan.prunes) docker.bytesOf(kind),
      for (final items in plan.removals.values)
        for (final item in items) item.bytes,
    ].fold(0, (sum, bytes) => sum + bytes);
  }

  /// A scan is running. A report can be incomplete without one (a cancelled
  /// scan): its app bundles were never measured.
  bool get isMeasuring => status == CleanerAppStorageStatus.scanning;

  List<AppCleanGroup> get groups => [
    for (final entry in report?.entries ?? const <AppSpaceEntry>[])
      ...AppCleanGroup.of(entry),
  ];

  bool isTargetSelected(AppCleanGroup group, EditorCleanTarget target) =>
      selectedGroups.contains(group.id) &&
      !excludedTargets.contains(target.path);

  /// True when all of [group] is checked, false when none, null when some.
  bool? groupSelection(AppCleanGroup group) {
    final checked = group.targets
        .where((target) => isTargetSelected(group, target))
        .length;
    if (checked == 0) return false;
    return checked == group.targets.length ? true : null;
  }

  /// Checked targets not already being cleaned.
  List<EditorCleanTarget> get selectedTargets => [
    for (final group in groups)
      for (final target in group.targets)
        if (isTargetSelected(group, target) &&
            !pendingPaths.contains(target.path))
          target,
  ];

  int get selectedBytes =>
      selectedTargets.fold<int>(0, (sum, target) => sum + target.bytes);

  CleanerAppStorageState copyWith({
    CleanerAppStorageStatus? status,
    AppSpaceReport? report,
    int? done,
    int? total,
    Set<String>? selectedGroups,
    Set<String>? excludedTargets,
    Set<String>? knownGroups,
    Set<String>? pendingPaths,
    String? errorMessage,
    Object? focusedAppId = _keep,
    Set<DockerCleanKind>? dockerSelected,
    Set<String>? dockerExcluded,
    Object? dockerStep = _keep,
    Object? dockerFreed = _keep,
    Object? dockerError = _keep,
    Set<String>? simulatorSelected,
    bool? isCleaningSimulators,
    Object? simulatorFreed = _keep,
    Object? simulatorError = _keep,
  }) => CleanerAppStorageState(
    status: status ?? this.status,
    report: report ?? this.report,
    done: done ?? this.done,
    total: total ?? this.total,
    selectedGroups: selectedGroups ?? this.selectedGroups,
    excludedTargets: excludedTargets ?? this.excludedTargets,
    knownGroups: knownGroups ?? this.knownGroups,
    pendingPaths: pendingPaths ?? this.pendingPaths,
    errorMessage: errorMessage ?? this.errorMessage,
    focusedAppId: identical(focusedAppId, _keep)
        ? this.focusedAppId
        : focusedAppId as String?,
    dockerSelected: dockerSelected ?? this.dockerSelected,
    dockerExcluded: dockerExcluded ?? this.dockerExcluded,
    dockerStep: identical(dockerStep, _keep)
        ? this.dockerStep
        : dockerStep as DockerCleanKind?,
    dockerFreed: identical(dockerFreed, _keep)
        ? this.dockerFreed
        : dockerFreed as int?,
    dockerError: identical(dockerError, _keep)
        ? this.dockerError
        : dockerError as String?,
    simulatorSelected: simulatorSelected ?? this.simulatorSelected,
    isCleaningSimulators: isCleaningSimulators ?? this.isCleaningSimulators,
    simulatorFreed: identical(simulatorFreed, _keep)
        ? this.simulatorFreed
        : simulatorFreed as int?,
    simulatorError: identical(simulatorError, _keep)
        ? this.simulatorError
        : simulatorError as String?,
  );

  @override
  List<Object?> get props => [
    status,
    report,
    done,
    total,
    selectedGroups,
    excludedTargets,
    knownGroups,
    pendingPaths,
    errorMessage,
    focusedAppId,
    dockerSelected,
    dockerExcluded,
    dockerStep,
    dockerFreed,
    dockerError,
    simulatorSelected,
    isCleaningSimulators,
    simulatorFreed,
    simulatorError,
  ];
}

const Object _keep = Object();
