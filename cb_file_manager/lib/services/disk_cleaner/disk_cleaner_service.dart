import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:cb_native/cb_native.dart';
import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:win32/win32.dart' as win32;

import '../../helpers/core/filesystem_utils.dart';
import '../../helpers/core/io_extensions.dart';
import '../../helpers/files/recycle_bin_reader.dart';
import '../../helpers/files/trash_manager.dart';
import '../app_insights/app_insights_models.dart';
import '../../utils/app_logger.dart';
import 'cleaner_categories.dart';
import 'cleaner_agent_review.dart';
import 'cleaner_models.dart';
import 'cleaner_safety.dart';
import 'cleaner_system_protection.dart';
import 'cleaner_paths.dart';
import 'cleaner_xcode_cache.dart';
import 'cleaner_trash_progress.dart';
import 'cleaner_audited_rules.dart';
import 'cleaner_quick_clean.dart';
import 'macos_cleaner_platform.dart';
import 'disk_cleaner_isolate.dart';
import 'disk_tree_node.dart';
import 'full_disk_scan_isolate.dart';
import 'scan_target_resolver.dart';
import 'windows_known_folders.dart';

enum DiskCleanerAgentActivityType {
  scanStarted,
  scanProgress,
  scanDone,
  scanFailed,
}

class DiskCleanerAgentActivity {
  final DiskCleanerAgentActivityType type;
  final String? ownerTabId;
  final String message;
  final int itemsFound;
  final int bytesFound;
  final String currentPath;
  final ScanReport? report;

  const DiskCleanerAgentActivity({
    required this.type,
    this.ownerTabId,
    this.message = '',
    this.itemsFound = 0,
    this.bytesFound = 0,
    this.currentPath = '',
    this.report,
  });
}

class CleanerScanContext {
  final String scanId;
  final String ownerTabId;
  final DiskTreeNode root;
  final String? selectedPath;
  final String? chartPath;
  final bool isScanning;
  final bool isCached;
  final AppStorageReport? appStorageReport;
  final String? selectedAppId;
  final bool appInsightsSharedWithAgent;
  final DateTime updatedAt;
  final List<DiskTreeNode>? Function(List<DiskTreeNode>, bool)? selectTargets;
  final bool Function(DiskTreeNode, CleanerItemAnalysis?)? reviewItem;
  final bool Function(CleanerReviewGroup, CleanerItemAnalysis)? reviewGroup;

  /// Paths the scan could not measure fully, for explaining missing space.
  final List<FullDiskScanCoverageIssue> coverageIssues;

  /// Large paths with old filesystem activity. Evidence only.
  final List<FullDiskScanInsight> oldLargeItems;

  const CleanerScanContext({
    required this.scanId,
    required this.ownerTabId,
    required this.root,
    this.selectedPath,
    this.chartPath,
    this.isScanning = false,
    this.isCached = false,
    this.appStorageReport,
    this.selectedAppId,
    this.appInsightsSharedWithAgent = false,
    required this.updatedAt,
    this.selectTargets,
    this.reviewItem,
    this.reviewGroup,
    this.coverageIssues = const [],
    this.oldLargeItems = const [],
  });
}

class CleanerSelectionResult {
  final List<DiskTreeNode> selected;
  final String? error;

  /// Requested path -> real scanned path, for near misses that were fixed.
  final Map<String, String> corrections;

  const CleanerSelectionResult({
    this.selected = const [],
    this.error,
    this.corrections = const {},
  });
}

class _TrackedScanChanges {
  final int version;
  final List<String> directories;

  const _TrackedScanChanges({required this.version, required this.directories});
}

class _FullScanChangeTracker {
  static const int _maxTrackedDirectories = 4096;

  final String rootPath;
  final Map<String, int> _dirtyDirectories = <String, int>{};
  StreamSubscription<FileSystemEvent>? _subscription;
  var _version = 0;
  var _isReliable = true;

  _FullScanChangeTracker(String path)
    : rootPath = _normalizeTrackedScanPath(path);

  bool get isUsable => _isReliable && _subscription != null;

  void start() {
    if (isUsable) return;
    _isReliable = true;
    try {
      _subscription = Directory(rootPath)
          .watch(recursive: true)
          .listen(
            _recordEvent,
            onError: (_) {
              _isReliable = false;
              unawaited(_subscription?.cancel() ?? Future<void>.value());
              _subscription = null;
            },
            cancelOnError: false,
          );
    } catch (_) {
      _isReliable = false;
      _subscription = null;
    }
  }

  _TrackedScanChanges snapshot() => _TrackedScanChanges(
    version: _version,
    directories: _dirtyDirectories.keys.toList(growable: false),
  );

  void acknowledge(_TrackedScanChanges snapshot) {
    _dirtyDirectories.removeWhere((_, version) => version <= snapshot.version);
  }

  void _recordEvent(FileSystemEvent event) {
    if (!_isReliable) return;
    final dirtyDirectory = _parentDirectory(event.path);
    if (!_isWithinRoot(dirtyDirectory)) return;
    _dirtyDirectories[dirtyDirectory] = ++_version;
    if (_dirtyDirectories.length > _maxTrackedDirectories) {
      _isReliable = false;
      unawaited(_subscription?.cancel() ?? Future<void>.value());
      _subscription = null;
    }
  }

  bool _isWithinRoot(String path) {
    return fullScanPathsWithinRoot(rootPath, path);
  }

  String _parentDirectory(String path) {
    final normalized = _normalizeTrackedScanPath(path);
    if (normalized == rootPath) return rootPath;
    final separator = normalized.lastIndexOf('\\');
    if (separator <= 2) return rootPath;
    return normalized.substring(0, separator);
  }
}

/// Narrow seam for tests that need to exercise service cache lifecycle
/// without traversing a real drive.
@visibleForTesting
typedef FullDiskScanSpawner =
    Future<FullDiskScanHandle> Function({
      required String drivePath,
      int maxDepth,
      int minDisplayEntryBytes,
      int maxChildrenPerDirectory,
      List<FullDiskJunkRule> junkRules,
      DiskTreeNode? baseRoot,
      DiskScanJournalCursor? journalCursor,
      List<FullDiskScanInsight> baseOldLargeItems,
      List<String> trackedDirtyDirectories,
      bool hasTrackedChanges,
      void Function(FullDiskScanResult result)? onCompleted,
    });

String _normalizeTrackedScanPath(String path) {
  var normalized = path.trim().replaceAll('/', '\\').toUpperCase();
  while (normalized.length > 3 && normalized.endsWith('\\')) {
    normalized = normalized.substring(0, normalized.length - 1);
  }
  return normalized;
}

/// Returns whether a filesystem event belongs to a tracked scan root.
///
/// This small seam is also used by deterministic tests because Windows can
/// report event paths with a different casing or separator style than the
/// path passed to [Directory.watch].
@visibleForTesting
bool fullScanPathsWithinRoot(String rootPath, String eventPath) {
  final normalizedRoot = _normalizeTrackedScanPath(rootPath);
  final normalizedEvent = _normalizeTrackedScanPath(eventPath);
  return normalizedEvent == normalizedRoot ||
      normalizedEvent.startsWith(
        normalizedRoot.endsWith('\\') ? normalizedRoot : '$normalizedRoot\\',
      );
}

class _CompletedFullScan {
  DiskTreeNode root;
  int nodeCount;
  int junkBytes;
  int cleanableCount;
  List<FullDiskScanInsight> oldLargeItems;
  List<String> inaccessible;
  List<FullDiskScanCoverageIssue> coverageIssues;
  DiskScanJournalCursor? journalCursor;
  final _FullScanChangeTracker changeTracker;
  int maxDepth;
  int minDisplayEntryBytes;
  int maxChildrenPerDirectory;
  Duration duration;
  FullDiskScanMode scanMode;
  int changedDirectoryCount;
  String? incrementalFallbackReason;

  _CompletedFullScan({
    required this.root,
    required this.nodeCount,
    required this.junkBytes,
    required this.cleanableCount,
    required this.oldLargeItems,
    required this.inaccessible,
    required this.coverageIssues,
    required this.journalCursor,
    required this.changeTracker,
    required this.maxDepth,
    required this.minDisplayEntryBytes,
    required this.maxChildrenPerDirectory,
    required this.duration,
    required this.scanMode,
    required this.changedDirectoryCount,
    required this.incrementalFallbackReason,
  });

  FullDiskScanResult toResult() => FullDiskScanResult(
    root: root,
    nodeCount: nodeCount,
    junkBytes: junkBytes,
    cleanableCount: cleanableCount,
    duration: duration,
    inaccessible: inaccessible,
    coverageIssues: coverageIssues,
    oldLargeItems: oldLargeItems,
    scanMode: scanMode,
    changedDirectoryCount: changedDirectoryCount,
    journalCursor: journalCursor,
    incrementalFallbackReason: incrementalFallbackReason,
  );
}

int _countCleanableNodes(DiskTreeNode root) {
  var count = 0;
  final stack = <DiskTreeNode>[root];
  while (stack.isNotEmpty) {
    final node = stack.removeLast();
    if (node.fullPath.isNotEmpty && node.isJunk && !node.isSystemProtected) {
      count++;
    }
    stack.addAll(node.children);
  }
  return count;
}

/// Public façade for the Disk Cleaner skill.
///
/// All scan and clean operations route through this single service so the AI
/// tool layer (`tool_executor.dart`) and the companion UI screen produce
/// identical results from identical code paths.
class DiskCleanerService {
  DiskCleanerService._({FullDiskScanSpawner? fullDiskScanSpawner})
    : _fullDiskScanSpawner = fullDiskScanSpawner ?? spawnFullDiskScan,
      _trashForTesting = null,
      _readRecycleBin = streamRecycleBinEntries;

  @visibleForTesting
  DiskCleanerService.forTesting({
    required this._fullDiskScanSpawner,
    TrashManager? trashManager,
    Stream<SystemTrashItem> Function()? recycleBinReader,
  }) : _trashForTesting = trashManager,
       _readRecycleBin = recycleBinReader ?? streamRecycleBinEntries;

  static final DiskCleanerService instance = DiskCleanerService._();

  final FullDiskScanSpawner _fullDiskScanSpawner;
  final TrashManager? _trashForTesting;

  /// Reads `$Recycle.Bin\<SID>\$I*` directly; see [scanRecycleBin].
  final Stream<SystemTrashItem> Function() _readRecycleBin;

  final StreamController<DiskCleanerAgentActivity> _agentActivityController =
      StreamController<DiskCleanerAgentActivity>.broadcast();

  Stream<DiskCleanerAgentActivity> get agentActivityStream =>
      _agentActivityController.stream;

  void emitAgentActivity(DiskCleanerAgentActivity activity) {
    _agentActivityController.add(activity);
  }

  /// Pending cleanup items set by the UI when user enters confirm phase.
  /// The AI tool `get_pending_cleanup_review` reads from here.
  List<JunkItem>? pendingCleanupItems;
  int pendingCleanupBytes = 0;

  final Map<String, CleanerScanContext> _cleanerScanContexts = {};
  int _cleanerContextSequence = 0;
  final Map<String, DiskTreeNode> _inspectedCleanerItems = {};
  final Map<String, CleanerFullReview> _fullCleanerReviews = {};
  final Map<String, Set<CleanerReviewGroup>> _inspectedFullReviewGroups = {};
  final Map<String, _CompletedFullScan> _completedFullScans = {};

  CleanerScanHandle? _activeScan;

  /// Returns true while a scan is running. Used by callers that want to fail
  /// fast instead of throwing.
  bool get isScanning => _activeScan != null;

  void publishCleanerScanContext({
    required String ownerTabId,
    required DiskTreeNode? root,
    String? selectedPath,
    String? chartPath,
    bool isScanning = false,
    bool isCached = false,
    AppStorageReport? appStorageReport,
    String? selectedAppId,
    bool appInsightsSharedWithAgent = false,
    List<DiskTreeNode>? Function(List<DiskTreeNode>, bool)? selectTargets,
    bool Function(DiskTreeNode, CleanerItemAnalysis?)? reviewItem,
    bool Function(CleanerReviewGroup, CleanerItemAnalysis)? reviewGroup,
    List<FullDiskScanCoverageIssue> coverageIssues = const [],
    List<FullDiskScanInsight> oldLargeItems = const [],
  }) {
    if (root == null) {
      _cleanerScanContexts.remove(ownerTabId);
      _inspectedCleanerItems.remove(ownerTabId);
      _fullCleanerReviews.remove(ownerTabId);
      _inspectedFullReviewGroups.remove(ownerTabId);
      return;
    }

    if (!identical(_cleanerScanContexts[ownerTabId]?.root, root) ||
        isScanning ||
        isCached ||
        reviewItem == null) {
      _inspectedCleanerItems.remove(ownerTabId);
      _fullCleanerReviews.remove(ownerTabId);
      _inspectedFullReviewGroups.remove(ownerTabId);
    }

    _cleanerScanContexts[ownerTabId] = CleanerScanContext(
      scanId: 'cleaner_${++_cleanerContextSequence}',
      ownerTabId: ownerTabId,
      root: root,
      selectedPath: selectedPath,
      chartPath: chartPath,
      isScanning: isScanning,
      isCached: isCached,
      appStorageReport: appStorageReport,
      selectedAppId: selectedAppId,
      appInsightsSharedWithAgent: appInsightsSharedWithAgent,
      updatedAt: DateTime.now(),
      selectTargets: selectTargets,
      reviewItem: reviewItem,
      reviewGroup: reviewGroup,
      coverageIssues: coverageIssues,
      oldLargeItems: oldLargeItems,
    );
  }

  /// Focus a real row first, then publish its assessment in that same UI.
  /// This callback completes synchronously, so tool success means the visible
  /// screen accepted the interaction rather than merely queuing an event.
  CleanerItemInteractionResult interactWithCleanerScanItem({
    required String? ownerTabId,
    required String scanId,
    required String path,
    CleanerItemAnalysis? analysis,
  }) {
    final context = ownerTabId == null
        ? null
        : _cleanerScanContexts[ownerTabId];
    if (context == null || context.scanId != scanId) {
      return const CleanerItemInteractionResult(
        error:
            'Scan changed or is unavailable for this tab. Read get_current_cleaner_scan again.',
      );
    }
    if (context.isScanning || context.isCached || context.reviewItem == null) {
      return const CleanerItemInteractionResult(
        error:
            'Return to ready, fresh Disk usage results before inspecting items.',
      );
    }
    String normalize(String value) => CleanerPaths.key(value);
    final target = normalize(path);
    DiskTreeNode? node = _fullCleanerReviews[ownerTabId]?.pendingNodeForPath(
      path,
    );
    final stack = <DiskTreeNode>[context.root];
    while (node == null && stack.isNotEmpty) {
      final candidate = stack.removeLast();
      if (candidate.fullPath.isNotEmpty &&
          !identical(candidate, context.root) &&
          !RegExp(r'^[A-Z]:\\?$').hasMatch(target) &&
          normalize(candidate.fullPath) == target) {
        node = candidate;
        break;
      }
      stack.addAll(candidate.children);
    }
    String? correctedFrom;
    if (node == null) {
      // Models often copy long names slightly wrong; fix a unique near miss
      // instead of leaving the agent stuck.
      final match = resolveScanTarget(context.root, path);
      node = match.node;
      correctedFrom = match.correctedFrom;
      if (node == null) {
        return CleanerItemInteractionResult(
          error: _notATargetError(null, match.suggestions),
        );
      }
    }
    if (analysis != null) {
      if (!identical(_inspectedCleanerItems[ownerTabId], node)) {
        return const CleanerItemInteractionResult(
          error:
              'Call inspect_cleaner_scan_item for this exact item before publishing an analysis.',
        );
      }
      if (analysis.reason.trim().isEmpty || analysis.reason.length > 2000) {
        return const CleanerItemInteractionResult(
          error:
              'Supply a concrete analysis reason between 1 and 2000 characters.',
        );
      }
      if (analysis.selectForCleanup &&
          analysis.decision != CleanerItemDecision.clean) {
        return const CleanerItemInteractionResult(
          error:
              'Only CLEAN recommendations may be automatically checked. Leave REVIEW and KEEP for the user.',
        );
      }
      if (analysis.decision == CleanerItemDecision.clean &&
          (node.isSystemProtected ||
              CleanerCategories.byId(node.junkCategoryId ?? '')?.safety !=
                  CleanerSafety.safe)) {
        return const CleanerItemInteractionResult(
          error:
              'This item is not scanner-marked safe junk. Use REVIEW or KEEP and explain the evidence.',
        );
      }
    }
    if (!context.reviewItem!(node, analysis)) {
      return const CleanerItemInteractionResult(
        error: 'Cleaner results are no longer ready in the active tab.',
      );
    }
    if (analysis == null) _inspectedCleanerItems[ownerTabId!] = node;
    if (analysis != null) _fullCleanerReviews[ownerTabId]?.markReviewed(node);
    return CleanerItemInteractionResult(
      node: node,
      scanId: _cleanerScanContexts[ownerTabId]?.scanId,
      correctedFrom: correctedFrom,
    );
  }

  /// [paths] null keeps the single-item wording of the inspect tools.
  static String _notATargetError(List<String>? paths, List<String> closest) {
    final buffer = StringBuffer(
      paths == null
          ? 'Path is not an exact selectable scan target.'
          : 'Not an exact selectable scan target: ${paths.join(', ')}.',
    );
    if (closest.isNotEmpty) {
      buffer.write(
        ' Closest scanned paths: ${closest.join('; ')}. Copy one exactly.',
      );
    } else {
      buffer.write(' Read the scan again (search_cleaner_scan finds rows).');
    }
    return buffer.toString();
  }

  /// Changes only the visible selection. Deletion still needs UI review.
  /// Resolve every exact target before touching the selection, so a stale or
  /// invented path cannot cause a partial update or select an entire drive.
  CleanerSelectionResult selectCleanerScanItems({
    required String? ownerTabId,
    required String scanId,
    required List<String> paths,
    bool replace = true,
  }) {
    final context = ownerTabId == null
        ? null
        : _cleanerScanContexts[ownerTabId];
    if (context == null || context.scanId != scanId) {
      return const CleanerSelectionResult(
        error:
            'Scan changed or is unavailable for this tab. Read get_current_cleaner_scan again.',
      );
    }
    if (context.isScanning ||
        context.isCached ||
        context.selectTargets == null) {
      return const CleanerSelectionResult(
        error:
            'Selection is unavailable. Finish or refresh the scan and return to Disk usage results.',
      );
    }
    if (paths.isEmpty || paths.length > 100) {
      return const CleanerSelectionResult(
        error: 'Supply between 1 and 100 exact scanned paths.',
      );
    }
    String normalize(String path) => CleanerPaths.key(path);
    final wanted = paths.map(normalize).toSet();
    final found = <String, DiskTreeNode>{};
    final stack = <DiskTreeNode>[context.root];
    while (stack.isNotEmpty && found.length < wanted.length) {
      final node = stack.removeLast();
      final path = normalize(node.fullPath);
      if (wanted.contains(path) &&
          node.fullPath.isNotEmpty &&
          !identical(node, context.root) &&
          !RegExp(r'^[A-Z]:\\?$').hasMatch(path)) {
        found[path] = node;
      }
      stack.addAll(node.children);
    }
    final corrections = <String, String>{};
    final unresolved = <String>[];
    final suggestions = <String>[];
    for (final path in paths) {
      if (found.containsKey(normalize(path))) continue;
      final match = resolveScanTarget(context.root, path);
      final node = match.node;
      if (node == null) {
        unresolved.add(path);
        suggestions.addAll(match.suggestions);
        continue;
      }
      found[normalize(path)] = node;
      corrections[path] = node.fullPath;
    }
    if (found.values.any((node) => node.isSystemProtected)) {
      return const CleanerSelectionResult(
        error: 'System-protected items cannot be selected for cleanup.',
      );
    }
    if (unresolved.isNotEmpty) {
      return CleanerSelectionResult(
        error: _notATargetError(unresolved, suggestions.take(5).toList()),
      );
    }
    final selected = context.selectTargets!(
      {for (final path in wanted) found[path]!}.toList(),
      replace,
    );
    if (selected == null) {
      return const CleanerSelectionResult(
        error:
            'Cleaner results are no longer ready for selection. Read the scan again.',
      );
    }
    return CleanerSelectionResult(selected: selected, corrections: corrections);
  }

  CleanerScanContext? getCleanerScanContext({String? ownerTabId}) {
    if (ownerTabId != null && ownerTabId.isNotEmpty) {
      return _cleanerScanContexts[ownerTabId];
    }
    if (_cleanerScanContexts.isEmpty) return null;
    return _cleanerScanContexts.values.reduce(
      (a, b) => a.updatedAt.isAfter(b.updatedAt) ? a : b,
    );
  }

  /// Resumes an unfinished review of the same results. A full AI review
  /// ([aiAllGroups]) resumes only a full one: a stopped quick overview has
  /// already settled most groups from scan metadata alone.
  CleanerFullReview beginFullCleanerReview(
    String? ownerTabId, {
    bool aiAllGroups = false,
  }) {
    final context = _cleanerScanContexts[ownerTabId];
    if (context == null ||
        context.isScanning ||
        context.isCached ||
        context.reviewItem == null) {
      throw StateError('Open ready, fresh Cleaner results before reviewing.');
    }
    final existing = _fullCleanerReviews[ownerTabId];
    if (existing != null && identical(existing.root, context.root)) {
      existing.reconcileFallbacks();
    }
    if (existing != null &&
        !existing.isComplete &&
        identical(existing.root, context.root) &&
        (!aiAllGroups || existing.aiAllGroups)) {
      return existing;
    }
    final review = CleanerFullReview.deferred(context.root)
      ..aiAllGroups = aiAllGroups;
    _inspectedFullReviewGroups.remove(ownerTabId);
    _fullCleanerReviews[ownerTabId!] = review;
    return review;
  }

  CleanerFullReview? fullCleanerReview(String? ownerTabId) =>
      _fullCleanerReviews[ownerTabId];

  /// Verify the exact queued evidence for a bounded batch, focusing one
  /// representative. Membership is indexed; this never walks the whole tree.
  void inspectFullReviewGroups({
    required String? ownerTabId,
    required CleanerFullReview review,
    required List<CleanerReviewGroup> groups,
  }) {
    final context = _cleanerScanContexts[ownerTabId];
    if (context == null ||
        context.isCached ||
        context.isScanning ||
        !identical(_fullCleanerReviews[ownerTabId], review) ||
        !identical(context.root, review.root) ||
        groups.isEmpty ||
        groups.any((group) => !review.ownsGroup(group)) ||
        context.reviewItem == null ||
        !context.reviewItem!(groups.first.representative, null)) {
      throw StateError(
        'Cleaner batch evidence is stale or its UI is unavailable.',
      );
    }
    // The UI callback can publish a changed context or dispose the screen.
    if (!identical(_fullCleanerReviews[ownerTabId], review)) {
      throw StateError('Cleaner scan changed during batch inspection.');
    }
    (_inspectedFullReviewGroups[ownerTabId!] ??= {}).addAll(groups);
  }

  void applyFullReviewGroup({
    required String? ownerTabId,
    required CleanerFullReview review,
    required CleanerReviewGroup group,
    required CleanerItemAnalysis analysis,
    bool fallback = false,
  }) {
    final context = _cleanerScanContexts[ownerTabId];
    if (context == null ||
        context.isScanning ||
        context.isCached ||
        !identical(_fullCleanerReviews[ownerTabId], review) ||
        !identical(context.root, review.root) ||
        !review.ownsGroup(group) ||
        (!(_inspectedFullReviewGroups[ownerTabId]?.contains(group) ?? false) &&
            !identical(
              _inspectedCleanerItems[ownerTabId],
              group.representative,
            ))) {
      throw StateError('Cleaner group evidence is stale or was not inspected.');
    }
    if (analysis.reason.trim().isEmpty ||
        analysis.reason.length > 2000 ||
        (analysis.decision == CleanerItemDecision.clean && !group.canClean) ||
        (analysis.selectForCleanup &&
            analysis.decision != CleanerItemDecision.clean)) {
      throw StateError('Invalid Cleaner group assessment or unsafe selection.');
    }
    final accepted = context.reviewGroup?.call(group, analysis);
    if (accepted != true) {
      throw StateError(
        'Cleaner results are no longer ready in the active tab.',
      );
    }
    review.markGroupReviewed(group, analysis, fallback: fallback);
  }

  void clearCleanerScanContext(String ownerTabId) {
    _cleanerScanContexts.remove(ownerTabId);
    _inspectedCleanerItems.remove(ownerTabId);
    _fullCleanerReviews.remove(ownerTabId);
    _inspectedFullReviewGroups.remove(ownerTabId);
  }

  /// Lists every category the cleaner knows about.
  ///
  /// Uses the platform's own cleanup rules.
  List<CleanerCategory> listCategories({bool windowsOnly = true}) {
    if (windowsOnly && !CleanerPaths.isSupported) return const [];
    return CleanerCategories.all();
  }

  /// Changes to mounted volumes, including external disks attached on macOS.
  Stream<void> get driveChanges => Platform.isMacOS
      ? MacosCleanerPlatform.volumeChanges
      : const Stream<void>.empty();

  /// Returns free / total / used info for every supported mounted drive.
  Future<List<DriveSpace>> getDriveSpace() async {
    if (Platform.isMacOS) {
      _macosVolumes = await MacosCleanerPlatform.volumes();
      return _macosVolumes;
    }
    if (!Platform.isWindows) return const [];

    final drives = await getAllWindowsDrives();
    final result = <DriveSpace>[];
    for (final dir in drives) {
      final path = dir.path;
      final label = (dir.getProperty('driveLabel') as String?) ?? '';
      final requiresAdmin = dir.requiresAdmin;
      final info = _readDriveSpace(path);
      if (info == null) {
        result.add(
          DriveSpace(
            path: path,
            label: label,
            totalBytes: 0,
            freeBytes: 0,
            requiresAdmin: requiresAdmin,
          ),
        );
        continue;
      }
      result.add(
        DriveSpace(
          path: path,
          label: label,
          totalBytes: info.totalBytes,
          freeBytes: info.freeBytes,
          requiresAdmin: requiresAdmin,
        ),
      );
    }
    return result;
  }

  /// Free / total space of the volume holding [drivePath], or null when it
  /// cannot be read (non-Windows, unmounted or invalid path).
  DriveSpace? readDriveSpace(String drivePath) {
    if (Platform.isMacOS) {
      final matches =
          _macosVolumes
              .where((drive) => CleanerPaths.contains(drive.path, drivePath))
              .toList()
            ..sort(
              (a, b) => CleanerPaths.key(
                b.path,
              ).length.compareTo(CleanerPaths.key(a.path).length),
            );
      return matches.isEmpty ? null : matches.first;
    }
    final match = RegExp(r'^[A-Za-z]:').firstMatch(drivePath.trim());
    if (match == null) return null;
    final drive = '${match.group(0)!.toUpperCase()}\\';
    final info = _readDriveSpace(drive);
    if (info == null) return null;
    return DriveSpace(
      path: drive,
      label: '',
      totalBytes: info.totalBytes,
      freeBytes: info.freeBytes,
    );
  }

  List<DriveSpace> _macosVolumes = const [];

  /// Scans the requested categories, awaiting the final report.
  ///
  /// [drivePaths] is currently informational only — junk categories use
  /// per-user environment paths or absolute Windows paths, which target the
  /// system drive regardless of which drives the user "selected". Drive info
  /// is still threaded through so the report and `recycle_bin` rule can
  /// target every drive.
  ///
  /// [categoryIds] empty/null → all categories with `defaultEnabled: true`.
  /// [ruleFilter], when given, skips the rules it rejects.
  ///
  /// Throws [StateError] if a scan is already in progress.
  Future<ScanReport> scanJunk({
    required List<String> drivePaths,
    required List<String> categoryIds,
    void Function(ScanProgress)? onProgress,
    bool Function(String categoryId, CleanerPathRule rule)? ruleFilter,
  }) async {
    final handle = await _beginScan(
      drivePaths,
      categoryIds,
      ruleFilter: ruleFilter,
    );
    // Read the bin alongside the rule scan rather than after it. It never
    // throws, so a cancelled scan can leave it to finish unobserved.
    final binFuture = categoryIds.isEmpty || categoryIds.contains('recycle_bin')
        ? scanRecycleBin()
        : null;
    final progressSub = onProgress == null
        ? null
        : handle.progress.listen(onProgress);
    try {
      final report = await handle.future;
      if (handle.isCancelled) return report;
      if (binFuture != null) {
        final bin = await binFuture;
        if (bin.isNotEmpty) {
          final merged = Map<String, List<JunkItem>>.from(
            report.itemsByCategory,
          );
          merged['recycle_bin'] = bin;
          return ScanReport(
            drivesScanned: report.drivesScanned,
            itemsByCategory: merged,
            warnings: report.warnings,
            scannedAt: report.scannedAt,
          );
        }
      }
      return report;
    } finally {
      await progressSub?.cancel();
      // A scan started after this one was cancelled owns the slot now.
      if (identical(_activeScan, handle)) _activeScan = null;
    }
  }

  /// Streamed variant for UIs that want progress + final report.
  ///
  /// The returned [CleanerScanController] exposes a progress stream, a
  /// future report, and a cancel method.
  Future<CleanerScanController> scanJunkStream({
    required List<String> drivePaths,
    required List<String> categoryIds,
  }) async {
    final handle = await _beginScan(drivePaths, categoryIds);
    final completer = Completer<ScanReport>();
    final binFuture = categoryIds.isEmpty || categoryIds.contains('recycle_bin')
        ? scanRecycleBin()
        : null;

    handle.future
        .then((report) async {
          try {
            if (binFuture != null) {
              final bin = await binFuture;
              if (bin.isNotEmpty) {
                final merged = Map<String, List<JunkItem>>.from(
                  report.itemsByCategory,
                );
                merged['recycle_bin'] = bin;
                completer.complete(
                  ScanReport(
                    drivesScanned: report.drivesScanned,
                    itemsByCategory: merged,
                    warnings: report.warnings,
                    scannedAt: report.scannedAt,
                  ),
                );
                return;
              }
            }
            completer.complete(report);
          } catch (e, st) {
            if (!completer.isCompleted) completer.completeError(e, st);
          } finally {
            _activeScan = null;
          }
        })
        .catchError((Object e, StackTrace st) {
          if (!completer.isCompleted) completer.completeError(e, st);
          _activeScan = null;
        });

    return CleanerScanController._(
      progress: handle.progress,
      report: completer.future,
      onCancel: () {
        handle.cancel();
        if (!completer.isCompleted) {
          completer.complete(
            ScanReport(
              drivesScanned: handle.drivesScanned,
              itemsByCategory: const {},
              warnings: const ['cancelled'],
              scannedAt: DateTime.now(),
            ),
          );
        }
        _activeScan = null;
      },
    );
  }

  /// Cancels the in-flight scan, if any.
  void cancelActiveScan() {
    _activeScan?.cancel();
    _activeScan = null;
  }

  /// Deletes the items in [items], routing each through the safety check.
  ///
  /// [permanent] = true uses [File.delete] / [Directory.delete]. Otherwise the
  /// items are moved to the Recycle Bin via [TrashManager]. Recycle Bin items
  /// are always permanently deleted regardless of the flag because they are
  /// already in the Bin.
  /// Public entry: runs the full clean pipeline in a background isolate so
  /// the UI thread is never blocked by FFI preflight, directory expansion,
  /// MethodChannel awaits, or per-item logging. The main isolate only:
  ///  - spawns the worker
  ///  - bridges progress + failure prompts back through SendPort messages
  ///  - awaits the final [CleanReport]
  /// During preparation, [onProgress] uses total == 0 and done is the number
  /// of discovered targets, not deletions. Once the total is known, done
  /// restarts at the number of completed/skipped deletion targets.
  ///
  /// [onBytesProgress] weighs the same progress by size: bytes removed so far
  /// out of the bytes of every target that reaches a delete call. It moves
  /// while a large folder is being deleted, and is always called just before
  /// the [onProgress] call of the same update.
  ///
  /// [onShellProgress], called just before it, follows the Windows Recycle
  /// Bin, which moves a whole folder at once and so cannot report its bytes
  /// part by part. It receives how far the cleanup is, including the folder
  /// being moved (null while nothing is known), and how many entries the
  /// Shell has counted in the running batch, zero when it is not counting.
  Future<CleanReport> cleanJunk({
    required List<JunkItem> items,
    required bool permanent,
    void Function(int done, int total, String? currentPath)? onProgress,
    void Function(int doneBytes, int totalBytes)? onBytesProgress,
    void Function(double? fraction, int counted)? onShellProgress,
    Future<CleanFailureAction> Function(CleanFailureDetails details)?
    onDeleteFailure,
  }) async {
    void emit(
      int done,
      int total,
      String? currentPath,
      int doneBytes,
      int totalBytes,
      double? fraction,
      int counted,
    ) {
      onShellProgress?.call(fraction, counted);
      onBytesProgress?.call(doneBytes, totalBytes);
      onProgress?.call(done, total, currentPath);
    }

    if (_trashForTesting != null) {
      return _cleanJunkInternal(
        items: items,
        permanent: permanent,
        onProgress: onProgress == null && onBytesProgress == null ? null : emit,
        onDeleteFailure: onDeleteFailure,
      );
    }
    final receivePort = ReceivePort();
    final errorPort = ReceivePort();
    final exitPort = ReceivePort();
    SendPort? workerSend;
    final completer = Completer<CleanReport>();
    final rootIsolateToken = RootIsolateToken.instance;

    StreamSubscription<dynamic>? messageSub;
    StreamSubscription<dynamic>? errorSub;
    StreamSubscription<dynamic>? exitSub;

    void closePorts() {
      messageSub?.cancel();
      errorSub?.cancel();
      exitSub?.cancel();
      receivePort.close();
      errorPort.close();
      exitPort.close();
    }

    messageSub = receivePort.listen((dynamic msg) async {
      if (msg is SendPort) {
        workerSend = msg;
        return;
      }
      if (msg is _CleanProgressMessage) {
        try {
          emit(
            msg.done,
            msg.total,
            msg.currentPath,
            msg.doneBytes,
            msg.totalBytes,
            msg.fraction,
            msg.counted,
          );
        } catch (e, st) {
          AppLogger.warning(
            '[DiskCleaner] onProgress threw: $e',
            stackTrace: st,
          );
        }
        return;
      }
      if (msg is _CleanFailurePrompt) {
        var action = CleanFailureAction.skip;
        if (onDeleteFailure != null) {
          try {
            action = await onDeleteFailure(msg.details);
          } catch (e, st) {
            AppLogger.warning(
              '[DiskCleaner] onDeleteFailure threw: $e',
              stackTrace: st,
            );
          }
        }
        workerSend?.send(_CleanFailureResponse(msg.requestId, action));
        return;
      }
      if (msg is _CleanFinished) {
        if (!completer.isCompleted) {
          completer.complete(msg.report);
        }
        closePorts();
        return;
      }
      if (msg is _CleanFailed) {
        if (!completer.isCompleted) {
          completer.completeError(msg.error, msg.stackTrace);
        }
        closePorts();
        return;
      }
    });

    errorSub = errorPort.listen((dynamic err) {
      if (!completer.isCompleted) {
        completer.completeError(
          err is List && err.length >= 2 ? err[0] : err.toString(),
        );
      }
      closePorts();
    });

    exitSub = exitPort.listen((_) {
      if (!completer.isCompleted) {
        completer.completeError(
          StateError(
            '[DiskCleaner] Worker isolate exited before sending result',
          ),
        );
      }
      closePorts();
    });

    await Isolate.spawn<_CleanWorkerArgs>(
      _cleanWorkerEntry,
      _CleanWorkerArgs(
        replyTo: receivePort.sendPort,
        items: items,
        permanent: permanent,
        rootIsolateToken: rootIsolateToken,
      ),
      onError: errorPort.sendPort,
      onExit: exitPort.sendPort,
      errorsAreFatal: true,
      debugName: 'cb_file_manager.disk_cleaner',
    );

    return completer.future;
  }

  /// In-isolate implementation. Same logic as before, but reachable both
  /// directly (legacy callers in tests) and from the worker entry above.
  Future<CleanReport> _cleanJunkInternal({
    required List<JunkItem> items,
    required bool permanent,
    _CleanProgressSink? onProgress,
    Future<CleanFailureAction> Function(CleanFailureDetails details)?
    onDeleteFailure,
  }) async {
    final succeeded = <String>[];
    final failed = <String, String>{};
    final skippedUnsafe = <String>[];
    final skippedInUse = <String>[];
    final skippedByUser = <String>{};
    var skipAllRemainingDeletes = false;
    int freed = 0;

    // Progress must never move backward within a phase. Native batches report
    // in-flight completion (`done + completed`), and the per-item bookkeeping
    // loop that follows each batch restarts from the pre-batch `done`; without
    // this guard the bar visibly jumps back after every chunk.
    var reportedTotal = -1;
    var reportedDone = 0;
    // Bytes weigh the bar by what is actually removed: the scan already knows
    // every target's size, so nothing has to be counted before deleting, and
    // a large folder moves the bar while it is deleted instead of at its end.
    // [bytesSettled] covers finished targets; [bytesInFlight] the running
    // native call, from streamed file bytes or completed chunks.
    var bytesTotal = 0;
    var bytesSettled = 0;
    var bytesInFlight = 0;
    var bytesReported = 0;
    // The Recycle Bin batch running now: how much of it the Shell has worked
    // through, which is more than the bytes that already left their folder.
    var shellBytes = 0.0;
    var shellCounted = 0;
    var fractionReported = 0.0;
    void report(int done, int total, String? currentPath) {
      if (onProgress == null) return;
      final bytes = math.min(bytesTotal, bytesSettled + bytesInFlight);
      final bytesAdvanced = bytes > bytesReported;
      if (bytesAdvanced) bytesReported = bytes;
      if (total != reportedTotal) {
        reportedTotal = total;
        reportedDone = done;
      } else if (done > reportedDone) {
        reportedDone = done;
      } else if (done < reportedDone) {
        // Bookkeeping catching up behind native progress: its path belongs
        // to an item already counted, so showing it walks the label back.
        return;
      }
      if (total > 0 && bytesTotal > 0) {
        fractionReported = math.max(
          fractionReported,
          math.max(bytesReported, bytesSettled + shellBytes) / bytesTotal,
        );
      }
      onProgress(
        reportedDone,
        total,
        currentPath,
        bytesReported,
        bytesTotal,
        bytesTotal > 0 ? math.min(1, fractionReported) : null,
        shellCounted,
      );
    }

    void settleBytes(Iterable<JunkItem> finished) {
      for (final item in finished) {
        bytesSettled += item.sizeBytes;
      }
    }

    final trash = _trashForTesting ?? TrashManager();
    report(0, 0, null);
    final eligibleItems = <JunkItem>[];
    // A simulator booted since the scan is using these files again.
    final simulators = <String, bool>{};
    bool simulatorInUse(JunkItem item) =>
        item.categoryId == CleanerXcodeCache.simulatorCategoryId &&
        !simulators.putIfAbsent(
          CleanerXcodeCache.simulatorOf(item.path) ?? '',
          () => CleanerXcodeCache.isInShutDownSimulator(item.path),
        );
    for (final item in items) {
      if (CleanerCategories.byId(item.categoryId)?.reviewOnly == true ||
          (CleanerAuditedRules.cleanableIds.contains(item.categoryId) &&
              !(item.isContainerOnly
                  ? CleanerAuditedRules.matchesCleanablePath(
                      item.categoryId,
                      item.path,
                    )
                  : _auditedCleanupFile(item))) ||
          (_xcodeScanItem(item) &&
              (CleanerXcodeCache.rejects(item.categoryId, item.path) ||
                  simulatorInUse(item) ||
                  FileSystemEntity.typeSync(item.path, followLinks: false) !=
                      FileSystemEntityType.file)) ||
          CleanerSystemProtection.isProtected(item.path)) {
        skippedUnsafe.add(item.path);
      } else {
        eligibleItems.add(item);
      }
    }
    final expandedItems = await _expandDirectoryTargets(
      eligibleItems,
      onPreparing: (found, currentPath) {
        // Surface the directory being expanded so the UI can show
        // "Preparing files…" instead of appearing frozen on huge junk
        // folders (e.g. %TEMP% with tens of thousands of children).
        report(found, 0, currentPath);
      },
    );
    final total = expandedItems.length + skippedUnsafe.length;

    // Filter unsafe paths first and bucket the rest by handling strategy.
    // Bulk operations are batched into a single native IFileOperation call
    // (Windows) which avoids spawning powershell.exe per item — this is the
    // primary cost of the legacy implementation.
    final byPath = <String, JunkItem>{};
    final binItems = <JunkItem>[];
    final bulkItems = <JunkItem>[];
    // Duplicates are part of [total]; count them as done up front so the
    // bar can reach 100%.
    var duplicateCount = 0;

    for (final item in expandedItems) {
      final isBinItem =
          item.isRecycleBinItem || item.categoryId == 'recycle_bin';
      final safeByRule = CleanerPathSafety.isPathSafeToDelete(
        item.path,
        recycleBinItem: isBinItem,
      );
      // Allow paths the user explicitly selected from the disk tree. Keep the
      // stricter allowlist for scanner rules and AI-driven cleanup.
      if (CleanerSystemProtection.isProtected(item.path) ||
          (CleanerAuditedRules.cleanableIds.contains(item.categoryId) &&
              !_auditedCleanupFile(item)) ||
          (_xcodeScanItem(item) &&
              CleanerXcodeCache.rejects(item.categoryId, item.path)) ||
          (!safeByRule && !item.isUserSelected)) {
        skippedUnsafe.add(item.path);
        continue;
      }
      // Deduplicate by path; junk scans can produce the same path under
      // multiple categories.
      if (byPath.containsKey(item.path)) {
        duplicateCount++;
        continue;
      }
      byPath[item.path] = item;
      if (isBinItem) {
        binItems.add(item);
      } else {
        bulkItems.add(item);
      }
    }

    int done = skippedUnsafe.length + duplicateCount;
    // Skipped and duplicate targets never reach a delete call; leaving them
    // out keeps a skipped 10 GB folder from filling the bar before anything
    // was removed.
    for (final item in [...bulkItems, ...binItems]) {
      bytesTotal += item.sizeBytes;
    }
    report(done, total, null);

    void recordSuccess(JunkItem item, {String? actionLabel, bool log = true}) {
      succeeded.add(item.path);
      freed += item.sizeBytes;
      if (!log) return;
      AppLogger.info(
        '[DiskCleaner] ${actionLabel ?? (permanent ? "Deleted" : "Moved to Recycle Bin")}: ${item.path}',
      );
    }

    void recordSkippedInUse(
      JunkItem item, {
      String? blockedPath,
      String? actionLabel,
      bool log = true,
    }) {
      skippedInUse.add(item.path);
      if (!log) return;
      AppLogger.warning(
        '[DiskCleaner] Skipped in-use path during ${actionLabel ?? (permanent ? "permanent delete" : "recycle-bin move")}: ${item.path}'
        '${blockedPath != null && blockedPath != item.path ? ' | blocked by: $blockedPath' : ''}',
      );
    }

    void recordSkippedInUseMany(
      List<JunkItem> items, {
      String? actionLabel,
      bool log = true,
    }) {
      if (items.isEmpty) return;
      skippedInUse.addAll(items.map((item) => item.path));
      if (!log) return;
      AppLogger.warning(
        '[DiskCleaner] Skipped ${items.length} in-use item(s) during ${actionLabel ?? (permanent ? "permanent delete" : "recycle-bin move")} | first=${items.first.path}',
      );
    }

    void recordSkippedByUser(
      JunkItem item, {
      required String reason,
      String? actionLabel,
      bool log = true,
    }) {
      skippedByUser.add(item.path);
      if (!log) return;
      AppLogger.warning(
        '[DiskCleaner] Skipped by user during ${actionLabel ?? (permanent ? "permanent delete" : "recycle-bin move")}: ${item.path} | reason: $reason',
      );
    }

    void recordSkippedByUserMany(
      List<JunkItem> items, {
      required String reason,
      String? actionLabel,
      bool log = true,
    }) {
      if (items.isEmpty) return;
      skippedByUser.addAll(items.map((item) => item.path));
      if (!log) return;
      AppLogger.warning(
        '[DiskCleaner] Skipped ${items.length} item(s) by user during ${actionLabel ?? (permanent ? "permanent delete" : "recycle-bin move")} | first=${items.first.path} | reason: $reason',
      );
    }

    Future<bool> retryDeleteSingleItem(
      JunkItem item, {
      required void Function(String path, Object error) onError,
    }) async {
      final paths = [item.path];
      // A Recycle Bin entry is deleted from the bin whatever [permanent]
      // says; moving it to the bin again would leave it there.
      final ok = item.isRecycleBinItem || item.categoryId == 'recycle_bin'
          ? await trash.deleteRecycleBinEntries(paths, onError: onError)
          : permanent
          ? await trash.deleteMultiplePermanently(
              paths,
              chunkSize: 1,
              onError: onError,
            )
          : await trash.moveMultipleToTrashBatched(
              paths,
              chunkSize: 1,
              onError: onError,
              // Followed, so a large folder is not given up on midway.
              onProgress: (_) => report(reportedDone, reportedTotal, item.path),
            );
      return ok.contains(item.path);
    }

    Future<void> resolveFailedItem(
      JunkItem item, {
      String? fallbackReason,
      Object? error,
      String? actionLabel,
      bool knownInUse = false,
    }) async {
      var lastReason = fallbackReason;
      var lastError = error;
      var triedAsAdministrator = false;

      while (true) {
        if (skipAllRemainingDeletes) {
          recordSkippedByUser(
            item,
            reason: 'Skipped after user selected Skip all',
            actionLabel: actionLabel,
            log: false,
          );
          return;
        }

        final currentError = lastError;
        final canRetryAsAdministrator =
            Platform.isWindows &&
            !knownInUse &&
            !triedAsAdministrator &&
            currentError is FileSystemException &&
            currentError.osError?.errorCode == 5;
        final classification = knownInUse
            ? _DeleteFailureClassification(
                isInUse: true,
                reason: _fileInUseFailure,
                blockedPath: item.path,
              )
            : onDeleteFailure == null
            ? await _classifyDeleteFailure(item.path, permanent)
            : _DeleteFailureClassification(
                isInUse: false,
                reason:
                    lastReason ??
                    (permanent
                        ? 'Failed to delete'
                        : 'Failed to move to Recycle Bin'),
              );
        final effectiveReason =
            classification.isInUse || lastReason == null || lastReason.isEmpty
            ? classification.reason
            : lastReason;

        if (onDeleteFailure == null) {
          if (classification.isInUse) {
            recordSkippedInUse(
              item,
              blockedPath: classification.blockedPath,
              actionLabel: actionLabel,
            );
          } else {
            failed[item.path] = effectiveReason;
            AppLogger.warning(
              '[DiskCleaner] Failed ${actionLabel ?? (permanent ? "delete" : "move to Recycle Bin")}: ${item.path} | reason: $effectiveReason',
            );
          }
          return;
        }

        final action = await onDeleteFailure(
          CleanFailureDetails(
            item: item,
            reason: effectiveReason,
            isInUse: classification.isInUse,
            blockedPath: classification.blockedPath,
            permanent: permanent,
            canRetryAsAdministrator: canRetryAsAdministrator,
          ),
        );

        if (action == CleanFailureAction.skip ||
            action == CleanFailureAction.skipAll) {
          if (action == CleanFailureAction.skipAll) {
            skipAllRemainingDeletes = true;
          }
          if (classification.isInUse) {
            recordSkippedInUse(
              item,
              blockedPath: classification.blockedPath,
              actionLabel: actionLabel,
            );
          } else {
            recordSkippedByUser(
              item,
              reason: effectiveReason,
              actionLabel: actionLabel,
            );
          }
          return;
        }

        try {
          AppLogger.info(
            '[DiskCleaner] Retrying ${actionLabel ?? (permanent ? "permanent delete" : "recycle-bin move")}: ${item.path}',
          );
          final elevated = action == CleanFailureAction.retryAsAdministrator;
          // A callback cannot broaden elevation to non-permission failures.
          if (elevated && !canRetryAsAdministrator) {
            failed[item.path] = effectiveReason;
            return;
          }
          triedAsAdministrator |= elevated;
          lastError = null;
          final retried = elevated
              ? (await trash.retryDeleteAsAdministrator(
                  [item.path],
                  permanent:
                      permanent ||
                      item.isRecycleBinItem ||
                      item.categoryId == 'recycle_bin',
                )).contains(item.path)
              : await retryDeleteSingleItem(
                  item,
                  onError: (_, error) => lastError = error,
                );
          if (retried) {
            recordSuccess(item, actionLabel: actionLabel);
            return;
          }
          lastReason =
              lastError?.toString() ??
              (permanent
                  ? 'Retry failed to delete'
                  : 'Retry failed to move to Recycle Bin');
        } catch (e, st) {
          lastError = e;
          lastReason = '$e';
          AppLogger.error(
            '[DiskCleaner] Exception while retrying ${actionLabel ?? (permanent ? "delete" : "move to Recycle Bin")}: ${item.path}',
            error: e,
            stackTrace: st,
          );
        }
      }
    }

    // 1) Regular files/directories: delete in native batches first. Only
    // paths that actually fail surface a user decision or deeper
    // classification.
    if (bulkItems.isNotEmpty) {
      // A healthy item should participate in a real batch. The previous
      // 4/8/16-item ramp-up repeatedly paid the COM startup cost, and risky
      // extensions were sent through one IFileOperation call per file.
      const maxChunkSize = 64;

      var start = 0;
      while (start < bulkItems.length) {
        // Always yield to the event loop at the top of each chunk so the
        // UI can repaint and process the close-dialog frame even when the
        // cleaner is in the middle of a large bulk-skip pass.
        await Future<void>.delayed(Duration.zero);
        final chunkSize = skipAllRemainingDeletes ? 512 : maxChunkSize;
        final end = (start + chunkSize < bulkItems.length)
            ? start + chunkSize
            : bulkItems.length;
        final chunk = bulkItems.sublist(start, end);
        final batchedDeletes = <JunkItem>[];
        final autoSkippedInUse = <JunkItem>[];

        if (!skipAllRemainingDeletes) {
          AppLogger.info(
            '[DiskCleaner] Preparing ${permanent ? "permanent delete" : "recycle-bin move"} batch | range=${start + 1}-$end/$total | first=${chunk.first.path}',
          );
        }
        report(done, total, chunk.first.path);

        for (final item in chunk) {
          // Once Skip all is active, skip ALL FFI preflight (CreateFile +
          // Restart Manager). Each Restart Manager session start/end takes
          // 30-100ms and was being called for every item in a 512-file
          // chunk — that single loop alone could block the UI thread for
          // 15-50s. With Skip all active, only do cheap string-based
          // volatile detection and let the native batch handle the rest.
          final volatileBusy = _shouldTreatAsVolatileInUsePath(item.path);

          bool quickBusy = false;
          bool shouldProbe = false;

          if (!skipAllRemainingDeletes) {
            shouldProbe = _shouldProbePathBusyBeforeBatch(
              item.path,
              permanent,
              chunkIndex: start == 0 ? 0 : (start ~/ chunkSize),
            );
            quickBusy =
                shouldProbe && _isPathBusyByAnotherProcessQuick(item.path);
          }

          final isLikelyBusy = quickBusy || volatileBusy;
          if (!skipAllRemainingDeletes && (shouldProbe || volatileBusy)) {
            AppLogger.info(
              '[DiskCleaner] Delete preflight | path=${item.path} | shouldProbe=$shouldProbe | quickBusy=$quickBusy | volatileBusy=$volatileBusy | route=${isLikelyBusy ? "skip-in-use" : "batch"}',
            );
          }
          if (isLikelyBusy) {
            if (skipAllRemainingDeletes) {
              autoSkippedInUse.add(item);
            } else {
              await resolveFailedItem(
                item,
                actionLabel: permanent
                    ? 'permanent delete'
                    : 'recycle-bin move',
                knownInUse: true,
              );
              settleBytes([item]);
              done++;
              report(done, total, item.path);
            }
            continue;
          }

          // Lock diagnostics are intentionally lazy. Restart Manager costs
          // tens of milliseconds per file, so healthy items go straight into
          // the batch and only actual failures are classified later.
          batchedDeletes.add(item);
        }

        if (autoSkippedInUse.isNotEmpty) {
          recordSkippedInUseMany(
            autoSkippedInUse,
            actionLabel: permanent ? 'permanent delete' : 'recycle-bin move',
            log: false,
          );
          settleBytes(autoSkippedInUse);
          done += autoSkippedInUse.length;
          report(done, total, autoSkippedInUse.last.path);
        }

        if (batchedDeletes.isEmpty) {
          start = end;
          continue;
        }

        final paths = batchedDeletes
            .map((item) => item.path)
            .toList(growable: false);
        // Bytes of batchedDeletes[0, i), for calls that finish in order.
        final prefixBytes = List<int>.filled(batchedDeletes.length + 1, 0);
        for (var i = 0; i < batchedDeletes.length; i++) {
          prefixBytes[i + 1] = prefixBytes[i] + batchedDeletes[i].sizeBytes;
        }
        final batchBytes = prefixBytes.last;
        void batchProgress(int bytes) => bytesInFlight = math.max(
          bytesInFlight,
          math.min(batchBytes, bytes),
        );
        bytesInFlight = 0;
        report(done, total, paths.first);

        try {
          Set<String> ok;
          // Once the user chose Skip all, do not let each stuck batch burn
          // the full native timeout. For the Recycle Bin this limits silence,
          // not duration: at 200 ms every healthy folder was reported as
          // skipped while the Shell went on moving it.
          final fastSkipTimeout = skipAllRemainingDeletes
              ? (permanent
                    ? const Duration(milliseconds: 200)
                    : const Duration(seconds: 5))
              : null;
          final deleteErrors = <String, Object>{};
          if (permanent) {
            ok = await trash.deleteMultiplePermanently(
              paths,
              chunkSize: paths.length,
              timeoutOverride: fastSkipTimeout,
              // Results arrive out of order, so only streamed bytes count.
              onBytes: batchProgress,
              onChunkStart: (path, completed, _) =>
                  report(done + completed, total, path),
              onError: (path, error) => deleteErrors[path] = error,
            );
          } else {
            final clock = Stopwatch()..start();
            final shell = CleanerTrashProgress([
              for (final item in batchedDeletes) item.fileCount,
            ]);
            ok = await trash.moveMultipleToTrashBatched(
              paths,
              // macOS trashes one item at a time behind a platform-channel
              // call, so a whole-batch call reports nothing until it
              // returns. Smaller calls let the bar advance. Windows keeps
              // one IFileOperation batch.
              chunkSize: Platform.isMacOS
                  ? _macTrashProgressChunk
                  : paths.length,
              timeoutOverride: fastSkipTimeout,
              onError: (path, error) => deleteErrors[path] = error,
              onChunkStart: (path, completed, _) =>
                  report(done + completed, total, path),
              onProgress: (progress) {
                shellBytes = batchBytes * shell.update(progress, clock.elapsed);
                shellCounted = shell.counted;
                final finished = progress.completed.clamp(0, paths.length);
                batchProgress(prefixBytes[finished]);
                report(
                  done + finished,
                  total,
                  progress.currentPath.isEmpty ? null : progress.currentPath,
                );
              },
              // Trash chunks finish in order.
              onChunkDone: (completed, _) {
                final finished = completed.clamp(0, paths.length);
                batchProgress(prefixBytes[finished]);
                report(
                  done + finished,
                  total,
                  finished > 0 ? paths[finished - 1] : null,
                );
              },
            );
          }
          // Every target of the batch has an outcome now.
          bytesInFlight = 0;
          shellBytes = 0;
          shellCounted = 0;
          bytesSettled += batchBytes;

          var batchSuccessCount = 0;
          var batchSuccessBytes = 0;
          // The batch has already run: whatever it removed is reported as
          // removed even after Skip all. resolveFailedItem records the
          // failures as skipped once Skip all is active, without asking.
          for (final item in batchedDeletes) {
            if (ok.contains(item.path)) {
              recordSuccess(item, log: false);
              batchSuccessCount++;
              batchSuccessBytes += item.sizeBytes;
            } else {
              await resolveFailedItem(
                item,
                fallbackReason: deleteErrors[item.path]?.toString(),
                error: deleteErrors[item.path],
              );
            }
            done++;
            report(done, total, item.path);
          }
          if (batchSuccessCount > 0) {
            AppLogger.info(
              '[DiskCleaner] Finished ${permanent ? "permanent delete" : "recycle-bin move"} batch | success=$batchSuccessCount | bytes=$batchSuccessBytes | first=${batchedDeletes.first.path}',
            );
          }
        } catch (e) {
          bytesInFlight = 0;
          shellBytes = 0;
          shellCounted = 0;
          bytesSettled += batchBytes;
          for (var i = 0; i < batchedDeletes.length; i++) {
            final item = batchedDeletes[i];
            if (skipAllRemainingDeletes) {
              final remaining = batchedDeletes.sublist(i);
              recordSkippedByUserMany(
                remaining,
                reason: 'Skipped after user selected Skip all',
                actionLabel: permanent
                    ? 'permanent delete'
                    : 'recycle-bin move',
                log: false,
              );
              done += remaining.length;
              report(done, total, remaining.last.path);
              break;
            }
            await resolveFailedItem(item, fallbackReason: '$e', error: e);
            done++;
            report(done, total, item.path);
          }
        }

        start = end;
      }
    }

    // 2) Items already inside the Recycle Bin: one batch, deleted from the
    // bin. Only the entries that fail are asked about, one at a time.
    if (binItems.isNotEmpty) {
      await Future<void>.delayed(Duration.zero);
      const binLabel = 'delete from Recycle Bin';
      final paths = binItems.map((item) => item.path).toList(growable: false);
      final batchBytes = binItems.fold<int>(
        0,
        (sum, item) => sum + item.sizeBytes,
      );
      bytesInFlight = 0;
      report(done, total, paths.first);
      final deleteErrors = <String, Object>{};
      Set<String> ok;
      Object? batchError;
      try {
        ok = await trash.deleteRecycleBinEntries(
          paths,
          onChunkStart: (path, completed, _) =>
              report(done + completed, total, path),
          onBytes: (bytes) => bytesInFlight = math.max(
            bytesInFlight,
            math.min(batchBytes, bytes),
          ),
          onError: (path, error) => deleteErrors[path] = error,
        );
      } catch (e) {
        ok = const <String>{};
        batchError = e;
      }
      bytesInFlight = 0;
      bytesSettled += batchBytes;
      var binSuccessCount = 0;
      var binSuccessBytes = 0;
      for (final item in binItems) {
        if (ok.contains(item.path)) {
          recordSuccess(item, log: false);
          binSuccessCount++;
          binSuccessBytes += item.sizeBytes;
        } else {
          final error = deleteErrors[item.path] ?? batchError;
          await resolveFailedItem(
            item,
            fallbackReason: error is FileSystemException
                ? error.message
                : error?.toString() ?? 'Failed to delete from Recycle Bin',
            error: error,
            actionLabel: binLabel,
          );
        }
        done++;
        report(done, total, item.path);
      }
      if (binSuccessCount > 0) {
        AppLogger.info(
          '[DiskCleaner] Deleted from Recycle Bin | success=$binSuccessCount | bytes=$binSuccessBytes | first=${binItems.first.path}',
        );
      }
    }

    return CleanReport(
      freedBytes: freed,
      succeeded: succeeded,
      failed: failed,
      skippedUnsafe: skippedUnsafe,
      skippedInUse: skippedInUse,
      skippedByUser: skippedByUser.toList(growable: false),
      wasPermanent: permanent,
    );
  }

  Future<List<JunkItem>> _expandDirectoryTargets(
    List<JunkItem> items, {
    void Function(int found, String currentPath)? onPreparing,
  }) async {
    final expanded = <JunkItem>[];

    for (final item in items) {
      final isBinItem =
          item.isRecycleBinItem || item.categoryId == 'recycle_bin';
      if (isBinItem) {
        expanded.add(item);
        onPreparing?.call(expanded.length, item.path);
        continue;
      }

      final type = FileSystemEntity.typeSync(item.path, followLinks: false);
      if (type != FileSystemEntityType.directory) {
        expanded.add(item);
        onPreparing?.call(expanded.length, item.path);
        continue;
      }

      // Explicit user-selected directories should be deleted as directories.
      // Only scanner rules marked as container-only should expand to their
      // descendant files while preserving the folder itself.
      if (!item.isContainerOnly) {
        expanded.add(item);
        onPreparing?.call(expanded.length, item.path);
        continue;
      }

      AppLogger.info('[DiskCleaner] Expanding directory target: ${item.path}');
      onPreparing?.call(expanded.length, item.path);
      var childCount = 0;
      // Rust walks and stats the tree when package:cb_native is built.
      final baseCount = expanded.length;
      final native = await NativeFs.walk(
        roots: [item.path],
        stats: true,
        parallel: true,
        onProgress: (progress) => onPreparing?.call(
          baseCount + progress.counters[0],
          progress.currentPath,
        ),
        onEntries: (entries) {
          for (final entry in entries) {
            expanded.add(
              JunkItem(
                path: entry.path,
                sizeBytes: entry.size,
                fileCount: 1,
                lastModified: DateTime.fromMillisecondsSinceEpoch(
                  entry.modifiedMs,
                ),
                categoryId: item.categoryId,
              ),
            );
          }
        },
      );
      if (native != null) {
        childCount = expanded.length - baseCount;
      } else {
        // A cancelled/unavailable walk may have streamed partial output.
        // Preparation is read-only, so discard it before the Dart fallback.
        expanded.length = baseCount;
        try {
          await for (final entity in Directory(
            item.path,
          ).list(recursive: true, followLinks: false)) {
            final childType = FileSystemEntity.typeSync(
              entity.path,
              followLinks: false,
            );
            if (childType != FileSystemEntityType.file) {
              continue;
            }

            int size = 0;
            DateTime? modified;
            try {
              final stat = entity.statSync();
              size = stat.size;
              modified = stat.modified;
            } catch (_) {}

            expanded.add(
              JunkItem(
                path: entity.path,
                sizeBytes: size,
                fileCount: 1,
                lastModified: modified,
                categoryId: item.categoryId,
              ),
            );
            childCount++;

            // Yield periodically so the UI can repaint and the user sees the
            // "Preparing files…" status update instead of a frozen screen
            // while we walk huge junk directories (e.g. %TEMP%).
            if (childCount % 500 == 0) {
              onPreparing?.call(expanded.length, entity.path);
              await Future<void>.delayed(Duration.zero);
            }
          }
        } catch (e, st) {
          AppLogger.warning(
            '[DiskCleaner] Failed to fully expand directory target: ${item.path}',
            error: e,
            stackTrace: st,
          );
        }
      }
      onPreparing?.call(expanded.length, item.path);

      AppLogger.info(
        '[DiskCleaner] Expanded directory target: ${item.path} -> $childCount file(s)',
      );
    }

    return expanded;
  }

  /// Scanner-reported Xcode files, which must pass the Xcode path checks.
  /// Folders picked in the disk tree are explicit user choices: `xcode_junk`
  /// has whole-tree rules, so the tree tags them with that category too.
  static bool _xcodeScanItem(JunkItem item) =>
      item.categoryId == CleanerXcodeCache.categoryId ||
      item.categoryId == CleanerXcodeCache.simulatorCategoryId ||
      (item.categoryId == CleanerXcodeCache.junkCategoryId &&
          !item.isUserSelected);

  bool _auditedCleanupFile(JunkItem item) {
    try {
      if (FileSystemEntity.typeSync(item.path, followLinks: false) !=
          FileSystemEntityType.file) {
        return false;
      }
      final stat = File(item.path).statSync();
      return CleanerQuickClean.isEligible(
        JunkItem(
          path: item.path,
          sizeBytes: stat.size,
          lastModified: stat.modified,
          categoryId: item.categoryId,
        ),
        DateTime.now(),
      );
    } on FileSystemException {
      return false;
    }
  }

  /// Paths per macOS Trash platform call during cleanup.
  static const int _macTrashProgressChunk = 8;

  static const String _fileInUseFailure =
      'Skipped because the file is currently in use';

  Future<_DeleteFailureClassification> _classifyDeleteFailure(
    String path,
    bool permanent,
  ) async {
    final blockedPath = await _findBlockedDeletePath(path);
    if (blockedPath != null) {
      return _DeleteFailureClassification(
        isInUse: true,
        reason: _fileInUseFailure,
        blockedPath: blockedPath,
      );
    }
    if (Platform.isWindows && _hasRestartManagerLock(path)) {
      return const _DeleteFailureClassification(
        isInUse: true,
        reason: _fileInUseFailure,
      );
    }
    return _DeleteFailureClassification(
      isInUse: false,
      reason: permanent ? 'Failed to delete' : 'Failed to move to Recycle Bin',
    );
  }

  /// Maximum number of descendants probed when classifying a failed directory
  /// delete. The recursive probe used to be unbounded, which made the cleaner
  /// appear "stuck at 1/N" whenever a large junk directory contained a busy
  /// file deep in the tree. The cap keeps classification cheap (worst case
  /// ~200 fast `CreateFile` calls) while still catching the common cases
  /// (busy file at the top of a category folder).
  static const int _classifyMaxDescendants = 200;

  /// Hard deadline for the descendant probe. Once we cross this we stop
  /// walking and treat the failure as a generic delete failure — the user
  /// still gets a Skip / Skip all / Retry dialog.
  static const Duration _classifyDeadline = Duration(milliseconds: 750);

  Future<String?> _findBlockedDeletePath(String path) async {
    final entityType = FileSystemEntity.typeSync(path, followLinks: false);
    if (entityType == FileSystemEntityType.notFound) {
      return null;
    }

    if (_isPathBusyByAnotherProcessQuick(path)) {
      return path;
    }

    if (entityType != FileSystemEntityType.directory) {
      return null;
    }

    final deadline = DateTime.now().add(_classifyDeadline);
    var probed = 0;

    try {
      // Non-recursive first pass — most "in use" hits are top-level (e.g.
      // an open log file directly inside a category folder). Cheap and
      // deterministic.
      await for (final entity in Directory(
        path,
      ).list(recursive: false, followLinks: false)) {
        if (probed >= _classifyMaxDescendants ||
            DateTime.now().isAfter(deadline)) {
          return null;
        }
        if (_isPathBusyByAnotherProcessQuick(entity.path)) {
          return entity.path;
        }
        probed++;
      }
    } catch (_) {
      // Ignore traversal errors here; they are surfaced through the main
      // delete result. This pass is only for detecting in-use descendants.
    }

    // Bounded recursive pass — only run if we still have budget. This used
    // to be unbounded and was the primary source of the "clean is stuck at
    // 1/N" symptom on large junk directories.
    if (probed >= _classifyMaxDescendants || DateTime.now().isAfter(deadline)) {
      return null;
    }

    try {
      await for (final entity in Directory(
        path,
      ).list(recursive: true, followLinks: false)) {
        if (probed >= _classifyMaxDescendants ||
            DateTime.now().isAfter(deadline)) {
          return null;
        }
        if (_isPathBusyByAnotherProcessQuick(entity.path)) {
          return entity.path;
        }
        probed++;
      }
    } catch (_) {
      // Same rationale as above.
    }

    return null;
  }

  bool _isPathBusyByAnotherProcessQuick(String path) {
    if (!Platform.isWindows) {
      return false;
    }

    final nativePath = win32.PCWSTR(path.toNativeUtf16());
    try {
      final attributes = win32.GetFileAttributes(nativePath).value;
      if (attributes == 0xFFFFFFFF) {
        return false;
      }

      final isDirectory = (attributes & win32.FILE_ATTRIBUTE_DIRECTORY) != 0;
      // Fast "is another process holding this path" probe. Asking for zero
      // share is intentionally conservative: if someone else has the file open,
      // skip it here instead of letting a recycle-bin batch stall on it.
      final opened = win32.CreateFile(
        nativePath,
        win32.FILE_READ_ATTRIBUTES,
        win32.FILE_SHARE_NONE,
        null,
        win32.OPEN_EXISTING,
        isDirectory
            ? win32.FILE_FLAG_BACKUP_SEMANTICS
            : const win32.FILE_FLAGS_AND_ATTRIBUTES(0),
        null,
      );
      if (opened.value.isValid) {
        win32.CloseHandle(opened.value);
        return false;
      }

      final error = opened.error;
      return error == win32.ERROR_SHARING_VIOLATION ||
          error == win32.ERROR_LOCK_VIOLATION ||
          error == win32.ERROR_USER_MAPPED_FILE;
    } finally {
      calloc.free(nativePath);
    }
  }

  bool _shouldProbePathBusyBeforeBatch(
    String path,
    bool permanent, {
    required int chunkIndex,
  }) {
    if (permanent) {
      return false;
    }

    final lowerPath = path.toLowerCase();

    // First recycle-bin batch is the most user-visible point of failure.
    // Probe every local file there so a single locked temp artifact does not
    // enter IFileOperation and stall the whole batch on item #1.
    if (chunkIndex == 0) {
      return true;
    }

    return lowerPath.endsWith('.dll') ||
        lowerPath.endsWith('.node') ||
        lowerPath.endsWith('.exe') ||
        lowerPath.endsWith('.pyd') ||
        lowerPath.endsWith('.sys') ||
        lowerPath.endsWith('.ocx') ||
        lowerPath.endsWith('.msi') ||
        lowerPath.endsWith('.tmp') ||
        lowerPath.endsWith('.log') ||
        lowerPath.endsWith('.etl');
  }

  bool _shouldTreatAsVolatileInUsePath(String path) {
    final lowerPath = path.toLowerCase().replaceAll('/', r'\');
    // These locations are actively written by background runtimes (OneDrive,
    // WebView2/Chromium, LevelDB). Restart Manager often cannot identify the
    // holder, but Windows IFileOperation can still block indefinitely while
    // trying to move the file to Recycle Bin. Treat them as volatile/in-use and
    // skip them instead of letting a single live log stall the cleaner.
    final isBrowserRuntimeCache =
        lowerPath.contains(r'\code cache\') ||
        lowerPath.contains(r'\gpucache\') ||
        lowerPath.contains(r'\cache_data\') ||
        lowerPath.contains(r'\shadercache\') ||
        lowerPath.contains(r'\local storage\leveldb\') ||
        lowerPath.contains(r'\session storage\') ||
        lowerPath.contains(r'\service worker\cache');
    if (isBrowserRuntimeCache) {
      return true;
    }

    final isLiveDatabaseOrLog =
        lowerPath.endsWith('.log') ||
        lowerPath.endsWith('.ldb') ||
        lowerPath.endsWith('.sqlite') ||
        lowerPath.endsWith('.sqlite-wal') ||
        lowerPath.endsWith('.sqlite-shm');
    if (!isLiveDatabaseOrLog) {
      return false;
    }

    return lowerPath.contains(r'\onedrive\') ||
        lowerPath.contains(r'\ebwebview\') ||
        lowerPath.contains(r'\webview2\') ||
        lowerPath.contains(r'\edge\') ||
        lowerPath.contains(r'\microsoftedge\') ||
        lowerPath.contains(r'\chrome\') ||
        lowerPath.contains(r'\chromium\') ||
        lowerPath.contains(r'\leveldb\') ||
        lowerPath.contains(r'\local storage\');
  }

  bool _hasRestartManagerLock(String path) {
    final bindings = _RestartManagerBindings.instance;
    final sessionHandle = calloc<Uint32>();
    final sessionKey = calloc<Uint16>(_RestartManagerBindings.sessionKeyLength);
    Pointer<Utf16>? pathPtr;
    Pointer<Pointer<Utf16>>? fileListPtr;

    try {
      final startResult = bindings.startSession(
        sessionHandle,
        0,
        sessionKey.cast(),
      );
      if (startResult != win32.ERROR_SUCCESS) {
        return false;
      }

      pathPtr = path.toNativeUtf16();
      fileListPtr = calloc<Pointer<Utf16>>(1)..value = pathPtr;

      final registerResult = bindings.registerResources(
        sessionHandle.value,
        1,
        fileListPtr,
        0,
        nullptr,
        0,
        nullptr,
      );
      if (registerResult != win32.ERROR_SUCCESS) {
        return false;
      }

      final procInfoNeeded = calloc<Uint32>();
      final procInfo = calloc<Uint32>()..value = 0;
      final rebootReasons = calloc<Uint32>();
      try {
        final listResult = bindings.getList(
          sessionHandle.value,
          procInfoNeeded,
          procInfo,
          nullptr,
          rebootReasons,
        );
        return listResult == win32.ERROR_MORE_DATA ||
            (listResult == win32.ERROR_SUCCESS && procInfoNeeded.value > 0);
      } finally {
        calloc.free(procInfoNeeded);
        calloc.free(procInfo);
        calloc.free(rebootReasons);
      }
    } catch (_) {
      return false;
    } finally {
      if (sessionHandle.value != 0) {
        bindings.endSession(sessionHandle.value);
      }
      if (fileListPtr != null) {
        calloc.free(fileListPtr);
      }
      if (pathPtr != null) {
        calloc.free(pathPtr);
      }
      calloc.free(sessionHandle);
      calloc.free(sessionKey);
    }
  }

  // ---------------------------------------------------------------------------
  // Full disk scan (TreeSize-style)
  // ---------------------------------------------------------------------------

  FullDiskScanHandle? _activeFullScan;

  /// Whether a full disk scan is currently running.
  bool get isFullScanning => _activeFullScan != null;

  /// Whether a completed scan for [drivePath] can be refreshed from its
  /// process-local filesystem change tracker or NTFS journal metadata.
  bool canUseIncrementalScan(String drivePath) {
    if (!Platform.isWindows) return false;
    if (!_isWindowsDriveRoot(drivePath)) return false;
    final cached = _completedFullScans[_fullScanKey(drivePath)];
    return cached?.changeTracker.isUsable == true ||
        cached?.journalCursor != null;
  }

  /// Returns the cached tree that an incremental refresh will update.
  DiskTreeNode? cachedFullScanRoot(String drivePath) {
    if (!canUseIncrementalScan(drivePath)) return null;
    return _completedFullScans[_fullScanKey(drivePath)]?.root;
  }

  /// Returns the most recent completed result for the canonical drive root.
  ///
  /// This lookup deliberately does not depend on the filesystem watcher or
  /// USN journal being usable. Those mechanisms only decide how a later
  /// explicit refresh is performed; an existing completed result remains
  /// useful evidence while either mechanism is unavailable.
  FullDiskScanResult? cachedFullScanResult(String drivePath) {
    if (!Platform.isWindows || !_isWindowsDriveRoot(drivePath)) return null;
    return _completedFullScans[_fullScanKey(drivePath)]?.toResult();
  }

  static String _fullScanKey(String drivePath) {
    var normalized = drivePath.trim().replaceAll('/', '\\').toUpperCase();
    while (normalized.endsWith(r'\')) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    return normalized;
  }

  static bool _isWindowsDriveRoot(String drivePath) {
    final normalized = drivePath.trim().replaceAll('/', '\\');
    return RegExp(r'^[A-Za-z]:\\$').hasMatch(normalized);
  }

  /// Scans the entire drive at [drivePath] recursively, building a tree of
  /// directory sizes. Returns a handle with progress stream and future result.
  ///
  /// After the scan completes, call [markJunkNodes] on the result tree to
  /// highlight which directories/files match known junk categories.
  Future<FullDiskScanHandle> scanFullDisk({
    required String drivePath,
    int maxDepth = 20,
    int minDisplayEntryBytes = defaultMinDisplayEntryBytes,
    int maxChildrenPerDirectory = defaultMaxChildrenPerDirectory,
  }) async {
    if (_activeFullScan != null) {
      throw StateError(
        'A full disk scan is already in progress; cancel it first.',
      );
    }
    if (!CleanerPaths.isSupported) {
      throw StateError('Full disk scan is supported on Windows and macOS.');
    }

    final cacheEligible = _isWindowsDriveRoot(drivePath);
    final cacheKey = cacheEligible ? _fullScanKey(drivePath) : '';
    final previous = cacheEligible ? _completedFullScans[cacheKey] : null;
    final trackedChanges = previous?.changeTracker.snapshot();
    final canReuseSettings =
        previous != null &&
        previous.maxDepth == maxDepth &&
        previous.minDisplayEntryBytes == minDisplayEntryBytes &&
        previous.maxChildrenPerDirectory == maxChildrenPerDirectory;
    final useTrackedChanges =
        previous?.changeTracker.isUsable == true && canReuseSettings;
    final useJournal =
        !useTrackedChanges &&
        previous?.journalCursor != null &&
        canReuseSettings;
    final trackedDirectories = trackedChanges == null
        ? const <String>[]
        : trackedChanges.directories;

    // A reliable watcher snapshot with no dirty directories is already the
    // completed result. Return it directly instead of spawning a worker whose
    // only job would be to copy the same tree through an isolate port.
    if (useTrackedChanges &&
        canReuseSettings &&
        trackedChanges != null &&
        trackedChanges.directories.isEmpty) {
      final result = FullDiskScanResult(
        root: previous.root,
        nodeCount: previous.nodeCount,
        junkBytes: previous.junkBytes,
        cleanableCount: previous.cleanableCount,
        duration: Duration.zero,
        inaccessible: previous.inaccessible,
        coverageIssues: previous.coverageIssues,
        oldLargeItems: previous.oldLargeItems,
        scanMode: FullDiskScanMode.incremental,
        changedDirectoryCount: 0,
        journalCursor: previous.journalCursor,
      );
      final completed = FullDiskScanHandle.completed(
        drivePath: drivePath,
        result: result,
      );
      _activeFullScan = completed;
      completed.future.whenComplete(() {
        if (identical(_activeFullScan, completed)) _activeFullScan = null;
      }).ignore();
      return completed;
    }

    void cacheCompletedResult(FullDiskScanResult result) {
      final cached =
          previous ??
          _CompletedFullScan(
            root: result.root,
            nodeCount: result.nodeCount,
            junkBytes: result.junkBytes ?? result.root.junkBytes,
            cleanableCount:
                result.cleanableCount ?? _countCleanableNodes(result.root),
            oldLargeItems: result.oldLargeItems,
            inaccessible: result.inaccessible,
            coverageIssues: result.coverageIssues,
            journalCursor: result.journalCursor,
            changeTracker: _FullScanChangeTracker(drivePath),
            maxDepth: maxDepth,
            minDisplayEntryBytes: minDisplayEntryBytes,
            maxChildrenPerDirectory: maxChildrenPerDirectory,
            duration: result.duration,
            scanMode: result.scanMode,
            changedDirectoryCount: result.changedDirectoryCount,
            incrementalFallbackReason: result.incrementalFallbackReason,
          );
      cached.root = result.root;
      cached.nodeCount = result.nodeCount;
      cached.junkBytes = result.junkBytes ?? result.root.junkBytes;
      cached.cleanableCount =
          result.cleanableCount ?? _countCleanableNodes(result.root);
      cached.oldLargeItems = result.oldLargeItems;
      cached.inaccessible = result.inaccessible;
      cached.coverageIssues = result.coverageIssues;
      cached.journalCursor = result.journalCursor ?? cached.journalCursor;
      cached.maxDepth = maxDepth;
      cached.minDisplayEntryBytes = minDisplayEntryBytes;
      cached.maxChildrenPerDirectory = maxChildrenPerDirectory;
      cached.duration = result.duration;
      cached.scanMode = result.scanMode;
      cached.changedDirectoryCount = result.changedDirectoryCount;
      cached.incrementalFallbackReason = result.incrementalFallbackReason;
      cached.changeTracker.start();
      if (trackedChanges != null) {
        cached.changeTracker.acknowledge(trackedChanges);
      }
      _completedFullScans[cacheKey] = cached;
    }

    final handle = await _fullDiskScanSpawner(
      drivePath: drivePath,
      maxDepth: maxDepth,
      minDisplayEntryBytes: minDisplayEntryBytes,
      maxChildrenPerDirectory: maxChildrenPerDirectory,
      junkRules: _fullDiskJunkRules(),
      baseRoot: (useTrackedChanges || useJournal) ? previous.root : null,
      journalCursor: useJournal ? previous.journalCursor : null,
      baseOldLargeItems: (useTrackedChanges || useJournal)
          ? previous.oldLargeItems
          : const <FullDiskScanInsight>[],
      trackedDirtyDirectories: useTrackedChanges
          ? trackedDirectories
          : const <String>[],
      hasTrackedChanges: useTrackedChanges,
      onCompleted: cacheEligible ? cacheCompletedResult : null,
    );
    _activeFullScan = handle;

    // Auto-clear when done, including when the scan fails or is cancelled.
    // A bare `.then` would skip the error path and leave the handle pinned,
    // after which every later scan throws "already in progress" until the
    // app restarts. The identity check keeps a slow completion from clearing
    // a newer scan that has since started.
    // Callers await `handle.future` themselves and handle its error, so this
    // bookkeeping branch is ignored rather than left as an unhandled error.
    handle.future.whenComplete(() {
      if (identical(_activeFullScan, handle)) _activeFullScan = null;
    }).ignore();

    return handle;
  }

  /// Cancels the in-flight full disk scan, if any.
  void cancelFullDiskScan() {
    _activeFullScan?.cancel();
    _activeFullScan = null;
  }

  /// Marks nodes in [root] that match known junk category paths.
  ///
  /// Two matching modes:
  /// - Rules WITHOUT includeGlobs: the entire resolved directory subtree is
  ///   junk (e.g. %TEMP%, browser cache dirs). Mark the node + all descendants.
  /// - Rules WITH includeGlobs: only individual FILES matching the glob inside
  ///   that directory are junk. The directory itself is NOT marked — only
  ///   matching leaf files get tagged.
  void markJunkNodes(DiskTreeNode root) {
    root.invalidateJunkCache();
    final categories = CleanerCategories.all();

    // Split rules into "whole directory" vs "glob-filtered"
    final wholeDirJunk = <String, String>{}; // upper path → category ID
    final globFilteredJunk = <_GlobRule>[];

    for (final cat in categories) {
      if (cat.reviewOnly) continue;
      for (final rule in cat.rules) {
        if (rule.scope != CleanerRuleScope.tree) continue;
        if (rule.source.kind == PathSourceKind.recycleBin) continue;
        final resolved = WindowsKnownFolders.resolve(rule.source);
        if (resolved == null || resolved.isEmpty) continue;

        if (rule.includeGlobs == null || rule.includeGlobs!.isEmpty) {
          // No glob filter → entire directory is junk
          wholeDirJunk[CleanerPaths.key(resolved)] = cat.id;
        } else {
          // Has glob filter → only matching files are junk
          globFilteredJunk.add(
            _GlobRule(
              basePath: CleanerPaths.key(resolved),
              categoryId: cat.id,
              globs: rule.includeGlobs!.map((g) => _globToRegex(g)).toList(),
            ),
          );
        }
      }
    }

    // Flatten once. Iterating `Map.entries` allocates an iterator and a
    // MapEntry per node, and this walk visits every node in the tree.
    final wholeDirRules = <_WholeDirRule>[
      for (final entry in wholeDirJunk.entries)
        _WholeDirRule(
          path: entry.key,
          prefix: CleanerPaths.prefix(entry.key),
          categoryId: entry.value,
        ),
    ];

    _markJunkRecursive(root, wholeDirRules, globFilteredJunk);
  }

  List<FullDiskJunkRule> _fullDiskJunkRules() {
    final rules = <FullDiskJunkRule>[];
    for (final category in CleanerCategories.all()) {
      if (category.reviewOnly) continue;
      for (final rule in category.rules) {
        if (rule.scope != CleanerRuleScope.tree) continue;
        if (rule.source.kind == PathSourceKind.recycleBin) continue;
        final resolved = WindowsKnownFolders.resolve(rule.source);
        if (resolved == null || resolved.isEmpty) continue;
        rules.add(
          FullDiskJunkRule(
            basePath: resolved,
            categoryId: category.id,
            includeGlobs: rule.includeGlobs ?? const <String>[],
          ),
        );
      }
    }
    return rules;
  }

  void _markJunkRecursive(
    DiskTreeNode node,
    List<_WholeDirRule> wholeDirJunk,
    List<_GlobRule> globFilteredJunk,
  ) {
    final upperPath = CleanerPaths.key(node.fullPath);

    // Check whole-directory rules: if this node IS the junk dir or inside it
    for (final rule in wholeDirJunk) {
      if (upperPath == rule.path || upperPath.startsWith(rule.prefix)) {
        _markSubtreeAsJunk(node, rule.categoryId);
        return; // Entire subtree is junk
      }
    }

    // Check glob-filtered rules: only mark individual files, not directories
    if (node.isFile && globFilteredJunk.isNotEmpty) {
      final fileName = _nodeBasename(node.fullPath).toUpperCase();
      final parentPath = CleanerPaths.key(_nodeParentDir(node.fullPath));
      for (final rule in globFilteredJunk) {
        // File must be inside (or recursively under) the rule's base path
        if (parentPath == rule.basePath ||
            parentPath.startsWith(CleanerPaths.prefix(rule.basePath))) {
          // Check if filename matches any of the globs
          for (final glob in rule.globs) {
            if (glob.hasMatch(fileName)) {
              node.junkCategoryId = rule.categoryId;
              break;
            }
          }
          if (node.junkCategoryId != null) break;
        }
      }
    }

    // Recurse into children
    for (final child in node.children) {
      _markJunkRecursive(child, wholeDirJunk, globFilteredJunk);
    }
  }

  void _markSubtreeAsJunk(DiskTreeNode node, String categoryId) {
    node.junkCategoryId = categoryId;
    for (final child in node.children) {
      _markSubtreeAsJunk(child, categoryId);
    }
  }

  /// Index of the last path separator, found by scanning characters.
  ///
  /// This used to be `path.lastIndexOf(RegExp(r'[\\/]'))`, which compiled a
  /// fresh RegExp on every call — and junk marking calls it twice for every
  /// file node in the tree, so a single scan compiled hundreds of thousands of
  /// throwaway patterns on the UI isolate.
  static int _lastSeparator(String path) {
    for (var i = path.length - 1; i >= 0; i--) {
      final code = path.codeUnitAt(i);
      if (code == 0x5C || code == 0x2F) return i; // '\' or '/'
    }
    return -1;
  }

  static String _nodeBasename(String path) {
    final i = _lastSeparator(path);
    return i < 0 ? path : path.substring(i + 1);
  }

  static String _nodeParentDir(String path) {
    final i = _lastSeparator(path);
    return i > 0 ? path.substring(0, i) : path;
  }

  static RegExp _globToRegex(String glob) {
    final buffer = StringBuffer('^');
    for (final ch in glob.split('')) {
      switch (ch) {
        case '*':
          buffer.write('.*');
          break;
        case '?':
          buffer.write('.');
          break;
        case '.':
        case '(':
        case ')':
        case '[':
        case ']':
        case '{':
        case '}':
        case r'\':
        case '+':
        case '|':
        case '^':
        case r'$':
          buffer.write(r'\');
          buffer.write(ch);
          break;
        default:
          buffer.write(ch);
      }
    }
    buffer.write(r'$');
    return RegExp(buffer.toString(), caseSensitive: false);
  }

  // ---------------------------------------------------------------------------
  // Internal helpers
  // ---------------------------------------------------------------------------

  Future<CleanerScanHandle> _beginScan(
    List<String> drivePaths,
    List<String> categoryIds, {
    bool Function(String categoryId, CleanerPathRule rule)? ruleFilter,
  }) async {
    if (_activeScan != null) throw CleanerScanBusyError();
    if (!CleanerPaths.isJunkScanSupported) {
      throw StateError(
        'DiskCleanerService junk scans are supported on Windows, macOS and Linux.',
      );
    }

    final selected = _resolveCategories(categoryIds);
    final resolvedRules = <ResolvedRule>[];
    for (final cat in selected) {
      for (final rule in cat.rules) {
        if (rule.source.kind == PathSourceKind.recycleBin) continue;
        if (ruleFilter != null && !ruleFilter(cat.id, rule)) continue;
        final base = WindowsKnownFolders.resolve(rule.source);
        if (base == null || base.isEmpty) continue;
        resolvedRules.add(
          ResolvedRule(
            categoryId: cat.id,
            basePath: base,
            includeGlobs: rule.includeGlobs,
            excludeGlobs: rule.excludeGlobs,
            minAge: rule.minAge,
            emptyOnly: rule.emptyOnly,
            recursive: rule.recursive,
            scope: rule.scope,
          ),
        );
      }
    }

    final handle = await spawnScanWithResolvedRules(
      drivesScanned: drivePaths.isEmpty
          ? [CleanerPaths.defaultRoot]
          : drivePaths,
      rules: resolvedRules,
    );
    _activeScan = handle;
    return handle;
  }

  List<CleanerCategory> _resolveCategories(List<String> ids) {
    if (ids.isEmpty) {
      return CleanerCategories.all()
          .where((c) => c.defaultEnabled)
          .toList(growable: false);
    }
    final out = <CleanerCategory>[];
    for (final id in ids) {
      final cat = CleanerCategories.byId(id);
      if (cat != null) out.add(cat);
    }
    return out;
  }

  /// Recycle Bin entries as junk items. Never throws.
  ///
  /// Reads the `$I` metadata files directly first: Shell enumeration
  /// materialises the whole bin before returning anything and took over 14 s
  /// for a 12k-item bin, where the direct read takes well under 2 s. Shell
  /// is only asked when the direct read finds nothing, which is also cheap
  /// for a bin that really is empty.
  @visibleForTesting
  Future<List<JunkItem>> scanRecycleBin() async {
    if (!Platform.isWindows) return const [];
    var items = <SystemTrashItem>[];
    try {
      items = await _readRecycleBin().toList();
    } catch (e) {
      AppLogger.warning('[DiskCleaner] Direct Recycle Bin read failed: $e');
    }
    try {
      if (items.isEmpty) {
        items = await (_trashForTesting ?? TrashManager())
            .getWindowsRecycleBinItems();
      }
      return [
        for (final item in items)
          JunkItem(
            path: item.recycleBinPath,
            sizeBytes: item.size,
            lastModified: item.trashedDate,
            categoryId: 'recycle_bin',
            isRecycleBinItem: true,
            originalPath: item.originalPath,
          ),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// Returns total/free bytes for [drivePath], or null on failure.
  _DriveSpaceRaw? _readDriveSpace(String drivePath) {
    if (!Platform.isWindows) return null;
    final drive = drivePath.endsWith('\\') ? drivePath : '$drivePath\\';
    final lpFree = calloc<Uint64>();
    final lpTotal = calloc<Uint64>();
    final lpTotalFree = calloc<Uint64>();
    try {
      final ok = win32.GetDiskFreeSpaceEx(
        win32.PCWSTR(drive.toNativeUtf16()),
        lpFree,
        lpTotal,
        lpTotalFree,
      ).value;
      if (!ok) return null;
      return _DriveSpaceRaw(lpTotal.value, lpFree.value);
    } catch (_) {
      return null;
    } finally {
      calloc.free(lpFree);
      calloc.free(lpTotal);
      calloc.free(lpTotalFree);
    }
  }
}

class _DriveSpaceRaw {
  final int totalBytes;
  final int freeBytes;
  const _DriveSpaceRaw(this.totalBytes, this.freeBytes);
}

/// Helper for glob-filtered junk rules used by [markJunkNodes].
/// A rule whose entire resolved directory subtree counts as junk.
///
/// [prefix] is precomputed because the alternative — building `'$path\\'` at
/// every node — allocates a string per rule per node.
class _WholeDirRule {
  final String path; // uppercased
  final String prefix; // uppercased, trailing separator
  final String categoryId;
  const _WholeDirRule({
    required this.path,
    required this.prefix,
    required this.categoryId,
  });
}

class _GlobRule {
  final String basePath; // uppercased
  final String categoryId;
  final List<RegExp> globs;
  const _GlobRule({
    required this.basePath,
    required this.categoryId,
    required this.globs,
  });
}

/// Caller-facing controller returned by [DiskCleanerService.scanJunkStream].
class CleanerScanController {
  final Stream<ScanProgress> progress;
  final Future<ScanReport> report;
  final void Function() _cancel;

  CleanerScanController._({
    required this.progress,
    required this.report,
    required void Function() onCancel,
  }) : _cancel = onCancel;

  void cancel() => _cancel();
}

class _DeleteFailureClassification {
  final bool isInUse;
  final String reason;
  final String? blockedPath;

  const _DeleteFailureClassification({
    required this.isInUse,
    required this.reason,
    this.blockedPath,
  });
}

typedef _RmStartSessionNative =
    Int32 Function(Pointer<Uint32>, Uint32, Pointer<Utf16>);
typedef _RmStartSessionDart =
    int Function(Pointer<Uint32>, int, Pointer<Utf16>);

typedef _RmRegisterResourcesNative =
    Int32 Function(
      Uint32,
      Uint32,
      Pointer<Pointer<Utf16>>,
      Uint32,
      Pointer<Void>,
      Uint32,
      Pointer<Pointer<Utf16>>,
    );
typedef _RmRegisterResourcesDart =
    int Function(
      int,
      int,
      Pointer<Pointer<Utf16>>,
      int,
      Pointer<Void>,
      int,
      Pointer<Pointer<Utf16>>,
    );

typedef _RmGetListNative =
    Int32 Function(
      Uint32,
      Pointer<Uint32>,
      Pointer<Uint32>,
      Pointer<Void>,
      Pointer<Uint32>,
    );
typedef _RmGetListDart =
    int Function(
      int,
      Pointer<Uint32>,
      Pointer<Uint32>,
      Pointer<Void>,
      Pointer<Uint32>,
    );

typedef _RmEndSessionNative = Int32 Function(Uint32);
typedef _RmEndSessionDart = int Function(int);

class _RestartManagerBindings {
  static const int sessionKeyLength = 33;
  static final _RestartManagerBindings instance = _RestartManagerBindings._();

  final DynamicLibrary _lib = DynamicLibrary.open('Rstrtmgr.dll');

  late final _RmStartSessionDart startSession = _lib
      .lookupFunction<_RmStartSessionNative, _RmStartSessionDart>(
        'RmStartSession',
      );

  late final _RmRegisterResourcesDart registerResources = _lib
      .lookupFunction<_RmRegisterResourcesNative, _RmRegisterResourcesDart>(
        'RmRegisterResources',
      );

  late final _RmGetListDart getList = _lib
      .lookupFunction<_RmGetListNative, _RmGetListDart>('RmGetList');

  late final _RmEndSessionDart endSession = _lib
      .lookupFunction<_RmEndSessionNative, _RmEndSessionDart>('RmEndSession');

  _RestartManagerBindings._();
}

// ---------------------------------------------------------------------------
// Background-isolate worker for cleanJunk
// ---------------------------------------------------------------------------
//
// The worker runs the entire clean pipeline (FFI preflight, directory
// expansion, native delete batches, logging) in a separate isolate so the
// UI thread stays responsive during long cleanup runs.
//
// Bridge protocol:
//  - main → worker: spawn args (reply port, items, permanent flag,
//    RootIsolateToken so MethodChannel works in the worker isolate)
//  - worker → main: SendPort handshake, then a stream of progress messages
//    and failure prompts
//  - main → worker: failure responses (skip / skipAll / retry)
//  - worker → main: final CleanReport or error message

class _CleanWorkerArgs {
  final SendPort replyTo;
  final List<JunkItem> items;
  final bool permanent;
  final RootIsolateToken? rootIsolateToken;

  const _CleanWorkerArgs({
    required this.replyTo,
    required this.items,
    required this.permanent,
    required this.rootIsolateToken,
  });
}

/// Cleanup progress: [done]/[total] count targets, [doneBytes]/[totalBytes]
/// weigh them by size (see [DiskCleanerService.cleanJunk]).
typedef _CleanProgressSink =
    void Function(
      int done,
      int total,
      String? currentPath,
      int doneBytes,
      int totalBytes,
      double? fraction,
      int counted,
    );

class _CleanProgressMessage {
  final int done;
  final int total;
  final String? currentPath;
  final int doneBytes;
  final int totalBytes;
  final double? fraction;
  final int counted;

  const _CleanProgressMessage(
    this.done,
    this.total,
    this.currentPath,
    this.doneBytes,
    this.totalBytes,
    this.fraction,
    this.counted,
  );
}

class _CleanFailurePrompt {
  final int requestId;
  final CleanFailureDetails details;

  const _CleanFailurePrompt(this.requestId, this.details);
}

class _CleanFailureResponse {
  final int requestId;
  final CleanFailureAction action;

  const _CleanFailureResponse(this.requestId, this.action);
}

class _CleanFinished {
  final CleanReport report;

  const _CleanFinished(this.report);
}

class _CleanFailed {
  final Object error;
  final StackTrace stackTrace;

  const _CleanFailed(this.error, this.stackTrace);
}

void _cleanWorkerEntry(_CleanWorkerArgs args) async {
  // MethodChannel calls (used by TrashManager → WindowsFileOperations) need
  // the binary messenger to be wired up in this isolate.
  if (args.rootIsolateToken != null) {
    BackgroundIsolateBinaryMessenger.ensureInitialized(args.rootIsolateToken!);
  }

  final controlPort = ReceivePort();
  args.replyTo.send(controlPort.sendPort);

  // Throttle progress messages so we never flood the main isolate's event
  // queue. The 80 ms window matches the UI-side throttle and is enough to
  // keep the bottom progress bar smooth without per-file message storms.
  var lastProgressSentAt = DateTime.fromMillisecondsSinceEpoch(0);
  const progressInterval = Duration(milliseconds: 80);
  var progressTotal = 0;
  var furthestDone = 0;
  var furthestBytes = 0;
  _CleanProgressMessage? deferredProgress;
  Timer? deferredProgressTimer;

  void sendNow(_CleanProgressMessage message) {
    deferredProgressTimer?.cancel();
    deferredProgressTimer = null;
    deferredProgress = null;
    lastProgressSentAt = DateTime.now();
    args.replyTo.send(message);
  }

  void sendProgress(
    int done,
    int total,
    String? currentPath,
    int doneBytes,
    int totalBytes,
    double? fraction,
    int counted,
  ) {
    // Native batch I/O can finish before its outcomes are classified below.
    // Do not replay a lower count while that bookkeeping catches up.
    final phaseChanged = total != progressTotal;
    if (phaseChanged) {
      progressTotal = total;
      furthestDone = 0;
    }
    if (done < furthestDone && doneBytes <= furthestBytes) return;
    furthestDone = math.max(furthestDone, done);
    furthestBytes = math.max(furthestBytes, doneBytes);
    final message = _CleanProgressMessage(
      furthestDone,
      total,
      currentPath,
      furthestBytes,
      totalBytes,
      fraction,
      counted,
    );
    final isFinal = total > 0 && done >= total;
    final elapsed = DateTime.now().difference(lastProgressSentAt);
    // Preparing → deleting must reach the UI at once: the tick that follows
    // may sit behind a slow native call, leaving the bar on "Preparing".
    if (phaseChanged || isFinal || elapsed >= progressInterval) {
      sendNow(message);
      return;
    }
    // Defer, never drop: the newest tick goes out when the window closes.
    deferredProgress = message;
    deferredProgressTimer ??= Timer(progressInterval - elapsed, () {
      final pending = deferredProgress;
      deferredProgressTimer = null;
      if (pending != null) sendNow(pending);
    });
  }

  // Pending failure-prompt completers, keyed by request id.
  var nextPromptId = 0;
  final pendingPrompts = <int, Completer<CleanFailureAction>>{};

  final controlSub = controlPort.listen((dynamic msg) {
    if (msg is _CleanFailureResponse) {
      final completer = pendingPrompts.remove(msg.requestId);
      completer?.complete(msg.action);
    }
  });

  Future<CleanFailureAction> bridgePrompt(CleanFailureDetails details) {
    final id = nextPromptId++;
    final completer = Completer<CleanFailureAction>();
    pendingPrompts[id] = completer;
    args.replyTo.send(_CleanFailurePrompt(id, details));
    return completer.future;
  }

  try {
    final report = await DiskCleanerService.instance._cleanJunkInternal(
      items: args.items,
      permanent: args.permanent,
      onProgress: sendProgress,
      onDeleteFailure: bridgePrompt,
    );
    deferredProgressTimer?.cancel();
    args.replyTo.send(_CleanFinished(report));
  } catch (e, st) {
    deferredProgressTimer?.cancel();
    args.replyTo.send(_CleanFailed(e, st));
  } finally {
    await controlSub.cancel();
    controlPort.close();
  }
}
