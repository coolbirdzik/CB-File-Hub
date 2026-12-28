export 'cleaner_dashboard.dart'
    show
        OldLargeEvidenceFilter,
        OldLargeEvidenceSections,
        filterOldLargeEvidence,
        splitOldLargeEvidence;

import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:cb_file_manager/design_system/cb_design_system.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:get_it/get_it.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../e2e/cb_e2e_config.dart';

import '../../../bloc/ai_agent/ai_agent_event.dart';
import '../../../bloc/ai_agent/ai_agent_state.dart';
import '../../../bloc/cleaner_app_insights/cleaner_app_insights_cubit.dart';
import '../../../bloc/cleaner_app_insights/cleaner_app_insights_state.dart';
import '../../../bloc/cleaner_app_leftovers/cleaner_app_leftovers.dart';
import '../../../bloc/cleaner_app_storage/cleaner_app_storage.dart';
import '../../../bloc/cleaner_memory/cleaner_memory_cubit.dart';
import '../../../bloc/cleaner_smart_clean/cleaner_smart_clean.dart';
import '../../../config/languages/app_localizations.dart';
import '../../../helpers/core/desktop_shortcuts.dart';
import '../../../helpers/files/external_app_helper.dart';
import '../../../helpers/files/windows_shell_context_menu.dart';
import '../../../ui/controllers/file_operations_handler.dart';
import '../../../ui/dialogs/open_with_dialog.dart';
import '../../../ui/components/common/browser_like_keyboard_shortcuts.dart';
import '../../../ui/components/common/shared_file_context_menu.dart';
import '../../../ui/tab_manager/components/tag_dialogs.dart' as tag_dialogs;
import '../../../ui/utils/entity_open_actions.dart';
import '../../../ui/utils/file_type_utils.dart';
import '../../../ui/utils/route.dart';
import '../../../services/ai/ai_provider_service.dart';
import '../../../services/local_ai/local_ai_advisor_service.dart';
import '../../../services/app_insights/app_insights_models.dart';
import '../../../services/app_insights/app_leftover_finder.dart';
import '../../../services/app_insights/app_leftover_scanner.dart';
import '../../../services/app_insights/app_uninstall_service.dart';
import '../../../services/app_insights/posix_app_inventory.dart';
import '../../../utils/app_logger.dart';
import '../../../services/app_insights/app_storage_analyzer.dart';
import '../../../services/app_insights/windows_app_inventory_service.dart';
import '../../../services/app_insights/mac_app_usage.dart';
import '../../../services/disk_cleaner/app_storage/app_space_insights.dart';
import '../../../services/disk_cleaner/app_storage/app_space_models.dart';
import '../../../services/disk_cleaner/app_storage/running_processes.dart';
import '../../../services/disk_cleaner/cleaner_categories.dart';
import '../../../services/disk_cleaner/cleaner_models.dart';
import '../../../services/disk_cleaner/cleaner_paths.dart';
import '../../../services/disk_cleaner/cleaner_quick_clean.dart';
import '../../../services/disk_cleaner/macos_cleaner_platform.dart';
import '../../../services/disk_cleaner/cleaner_tree_cleanup.dart';
import '../../../services/disk_cleaner/cleaner_growth_history_service.dart';
import '../../../services/disk_cleaner/cleaner_last_scan_service.dart';
import '../../../services/disk_cleaner/disk_cleaner_service.dart';
import '../../../services/disk_cleaner/disk_tree_node.dart';
import '../../../services/disk_cleaner/disk_tree_selection.dart';
import '../../../services/disk_cleaner/cleaner_agent_review.dart';
import 'cleaner_agent_analysis_panel.dart';
import 'cleaner_review_overview.dart';
import 'cleaner_dashboard.dart';
import '../../../services/disk_cleaner/full_disk_scan_isolate.dart';
import '../../tab_manager/core/tab_manager.dart';
import '../../widgets/app_progress_indicator.dart';
import '../ai_chat/ai_panel_controller.dart';
import 'cleaner_apps_view.dart';
import 'cleaner_app_storage_view.dart';
import 'cleaner_progress_widgets.dart';
import 'cleaner_leftovers_view.dart';
import 'cleaner_memory_view.dart';
import 'cleaner_modified_date.dart';
import 'cleaner_app_uninstall_dialog.dart';
import 'cleaner_smart_clean_view.dart';
import 'cleaner_audit_labels.dart';
import 'cleaner_utilities_shell.dart';
import 'package:cb_file_manager/config/translation_helper.dart';

/// Full disk analyzer + cleaner screen (TreeSize-style).
///
/// 2-panel layout after scan: collapsible tree view (left) + pie chart (right).
/// Junk categories are highlighted and tickable for deletion.
typedef CleanerCachedResultLookup =
    FullDiskScanResult? Function(String drivePath);

typedef CleanerFullDiskScanStarter =
    Future<FullDiskScanHandle> Function(String drivePath);

/// Finds the deepest displayed node that contains [path].
///
/// Old-large file evidence can refer to a file row folded into a directory's
/// aggregate row. This helper searches only the current in-memory display
/// tree, so revealing evidence never scans the drive or creates a deletion
/// target for a missing file.
DiskTreeNode? findNearestDisplayedTreeNodeForPath(
  DiskTreeNode root,
  String path,
) {
  final normalizedTarget = CleanerPaths.key(path);
  if (normalizedTarget.isEmpty) return null;

  DiskTreeNode? nearest;
  var nearestPathLength = -1;
  final stack = <DiskTreeNode>[root];
  while (stack.isNotEmpty) {
    final node = stack.removeLast();
    final normalizedNodePath = CleanerPaths.key(node.fullPath);
    if (normalizedNodePath.isNotEmpty &&
        normalizedNodePath.length > nearestPathLength &&
        AppStorageAnalyzer.isSameOrDescendant(
          normalizedTarget,
          normalizedNodePath,
        )) {
      nearest = node;
      nearestPathLength = normalizedNodePath.length;
    }
    stack.addAll(node.children);
  }
  return nearest;
}

/// Coordinates the two user-visible scan intents: setup may display a
/// completed result, while an explicit refresh always starts a scan.
@visibleForTesting
class CleanerScanCoordinator {
  final CleanerCachedResultLookup _cachedResultFor;
  final CleanerFullDiskScanStarter _startFullDiskScan;

  const CleanerScanCoordinator({
    required this._cachedResultFor,
    required this._startFullDiskScan,
  });

  FullDiskScanResult? cachedSetupResult(String drivePath) {
    return _cachedResultFor(drivePath);
  }

  Future<FullDiskScanHandle> forceRefresh(String drivePath) {
    return _startFullDiskScan(drivePath);
  }
}

class CbAgentCleanerScreen extends StatefulWidget {
  final String? tabId;
  final DiskCleanerService? cleanerService;
  final WindowsAppInventoryService? appInventoryService;

  const CbAgentCleanerScreen({
    super.key,
    this.tabId,
    this.cleanerService,
    this.appInventoryService,
  });

  @override
  State<CbAgentCleanerScreen> createState() => _CbAgentCleanerScreenState();
}

enum _Phase { setup, results, cleaned }

enum _CleanDeleteMode { recycleBin, permanent }

/// One-tap views over the scanned tree. These match how people actually think
/// about reclaiming space, instead of requiring them to walk the hierarchy.
enum _TreePreset { none, largeFiles, logsAndCaches, installers }

enum _CleanerSubFeature {
  smartClean,
  diskCleaner,
  appInsights,
  appLeftovers,
  appStorage,
  memory,
}

/// Disk usage and App Insights need the Windows/macOS scanners; Linux has
/// Smart Clean and the leftover app data page.
bool get _hasDiskTools => defaultTargetPlatform != TargetPlatform.linux;

/// Smart Clean only needs the per-user rule scan, which Linux has too.
bool get _hasSmartClean =>
    _hasDiskTools || defaultTargetPlatform == TargetPlatform.linux;

/// Every desktop has the Apps page. Windows measures apps from the
/// full-drive scan; macOS and Linux from the App storage scan.
bool get _hasAppInsights => true;

/// macOS and Linux build the Apps page from the App storage scan: no drive
/// picker, no Windows inventory, launch history or uninstaller.
bool get _usesPosixAppInsights =>
    defaultTargetPlatform == TargetPlatform.macOS ||
    defaultTargetPlatform == TargetPlatform.linux;

_CleanerSubFeature get _initialSubFeature => _hasSmartClean
    ? _CleanerSubFeature.smartClean
    : _CleanerSubFeature.appLeftovers;

class _AppInsightsEvidence {
  final InstalledAppInventoryResult inventory;
  final Map<String, AppUsageEvidence> usageByAppId;
  final List<String> warnings;
  final bool isPartial;

  const _AppInsightsEvidence({
    required this.inventory,
    required this.usageByAppId,
    required this.warnings,
    required this.isPartial,
  });
}

class _AppInsightsAnalysisRequest {
  final FullDiskScanResult scanResult;
  final _AppInsightsEvidence evidence;
  final Map<String, String> environment;

  const _AppInsightsAnalysisRequest({
    required this.scanResult,
    required this.evidence,
    required this.environment,
  });
}

AppStorageReport _analyzeAppInsightsInBackground(
  _AppInsightsAnalysisRequest request,
) {
  return const AppStorageAnalyzer().analyze(
    root: request.scanResult.root,
    scanResult: request.scanResult,
    apps: request.evidence.inventory.apps,
    usageByAppId: request.evidence.usageByAppId,
    inventoryWarnings: request.evidence.warnings,
    inventoryIsPartial: request.evidence.isPartial,
    environment: request.environment,
  );
}

/// Returns the canonical root used by the full-disk scan cache.
///
/// Drive pickers can return either `C:` or a slash-terminated variant. The
/// service only treats the latter as a drive-root scan, so callers must use
/// this form for both cache lookup and scan execution.
@visibleForTesting
String normalizeCleanerDriveRoot(String drivePath) {
  if (drivePath.trim().startsWith('/')) {
    return p.posix.normalize(drivePath.trim());
  }
  final normalized = drivePath.trim().replaceAll('/', '\\');
  final rootMatch = RegExp(r'^([A-Za-z]):\\*$').firstMatch(normalized);
  if (rootMatch == null) return normalized;
  return '${rootMatch.group(1)!.toUpperCase()}:\\';
}

class _CbAgentCleanerScreenState extends State<CbAgentCleanerScreen> {
  late final DiskCleanerService _service =
      widget.cleanerService ?? DiskCleanerService.instance;
  late final CleanerScanCoordinator _scanCoordinator;
  late final WindowsAppInventoryService _appInventoryService =
      widget.appInventoryService ?? WindowsAppInventoryService();
  final AppStorageAnalyzer _appStorageAnalyzer = const AppStorageAnalyzer();

  OutlinedBorder get _cleanerButtonShape =>
      const RoundedRectangleBorder(borderRadius: CbRadii.buttonAll);

  _Phase _phase = _Phase.setup;

  // Setup
  List<DriveSpace> _drives = [];
  StreamSubscription<void>? _driveChangesSub;
  int _driveRefreshGeneration = 0;
  String? _selectedDrive;
  String? _appInsightsDrive;
  bool _aiAvailable = false;

  /// Last completed scan per drive, keyed by [_normalizedDriveKey]. Drives the
  /// "previous scan" card on the setup screen; purely informational.
  final Map<String, CleanerLastScanSummary> _lastScanSummaries =
      <String, CleanerLastScanSummary>{};

  // Scan progress
  /// Full-disk progress is hot UI state. Keep it outside the screen's main
  /// rebuild path so a progress tick does not rebuild the tree, pie chart, and
  /// all of the Cleaner controls.
  final ValueNotifier<FullDiskScanProgress?> _diskProgressListenable =
      ValueNotifier<FullDiskScanProgress?>(null);
  bool _isScanningFullDisk = false;
  int _diskScanGeneration = 0;
  int _appInsightsGeneration = 0;
  Timer? _diskProgressContextTimer;
  static const Duration _diskProgressContextThrottle = Duration(
    milliseconds: 250,
  );

  // Cleanup progress
  bool _isCleaningJunk = false;
  Future<void> _cleanupTail = Future<void>.value();
  final Set<String> _queuedCleanupPaths = {};
  final Map<String, int> _queuedCleanupAncestors = {};
  int _cleanupCount = 0;
  int _activeCleanupBytes = 0;
  bool _activeCleanupPermanent = false;
  // Hot progress data lives in a ValueNotifier so only the progress bar
  // rebuilds during cleanup. Calling setState on every progress tick used
  // to rebuild the entire 2900-line screen — including the disk tree and
  // pie chart — and the bar appeared to stutter because each rebuild
  // costs more than the 16ms frame budget. Now the tree/pie are static
  // during cleanup, and only this notifier-driven section repaints.
  final ValueNotifier<_CleanProgressSnapshot> _cleanProgress =
      ValueNotifier<_CleanProgressSnapshot>(const _CleanProgressSnapshot());
  DateTime _lastCleanProgressUiUpdate = DateTime.fromMillisecondsSinceEpoch(0);
  static const Duration _cleanProgressUiThrottle = Duration(milliseconds: 80);
  // Trailing edge of the throttle: the newest tick that arrived inside the
  // throttle window. Dropping it left the bar showing a stale count for the
  // whole next native batch (one IFileOperation call can take seconds).
  _CleanProgressSnapshot? _pendingCleanProgress;
  Timer? _cleanProgressFlushTimer;

  // Pending confirmation before clean
  List<JunkItem> _pendingCleanItems = [];
  int _pendingCleanBytes = 0;
  _CleanDeleteMode _selectedCleanMode = _CleanDeleteMode.recycleBin;

  // Cleaned phase data
  List<JunkItem> _cleanedItems = [];
  int _cleanedFreedBytes = 0;
  int _cleanedFailureCount = 0;
  int _cleanedSkippedInUseCount = 0;
  int _cleanedSkippedByUserCount = 0;
  int _lastCleanSuccessCount = 0;

  /// Free space on the cleaned drive immediately before and after the run, so
  /// the cleaned screen can show the change rather than just a freed total.
  int? _freeBytesBeforeClean;
  int? _freeBytesAfterClean;
  bool _lastCleanWasPermanent = false;
  bool _skipAllDeleteFailures = false;
  bool _isPermanentDeleting = false;
  int _permanentDone = 0;
  int _permanentTotal = 0;

  // Results
  DiskTreeNode? _rootNode;
  DiskTreeNode? _aggregateCacheRoot;
  int _cachedJunkBytes = 0;
  int _cachedCleanableCount = 0;
  DiskTreeNode? _selectedNode; // node shown in pie chart
  DiskTreeNode? _chartNode;
  Timer? _chartUpdateTimer;
  final Set<DiskTreeNode> _selectedTreeTargets = <DiskTreeNode>{};
  final Set<String> _selectedTreePaths = <String>{};
  final Set<String> _reviewVisibleTreePaths = <String>{};
  final ValueNotifier<Set<String>> _selectedTreePathListenable =
      ValueNotifier<Set<String>>(const <String>{});
  final ValueNotifier<String?> _focusedTreePathListenable =
      ValueNotifier<String?>(null);
  String? _selectionAnchorPath;
  String? _publishedCleanerContextTabId;
  DiskTreeNode? _agentAnalysisRoot;
  DiskTreeNode? _agentInspectingNode;
  final Map<String, CleanerReviewedItem> _agentReviewedItems = {};
  final Set<DiskTreeNode> _agentCheckedTargets = {};
  StreamSubscription<AiAgentState>? _agentReviewStateSub;
  String? _agentReviewStateTabId;
  bool _agentReviewLoading = false;

  /// The running agent review assesses every group (see [_askAiFullReview]).
  bool _agentFullReviewRunning = false;

  /// Percent of scanned entries the running review has settled; drives the
  /// toolbar label without rebuilding the whole screen per model batch.
  final ValueNotifier<int> _agentReviewPercent = ValueNotifier<int>(0);
  bool _showCleanableOnly = false;
  _TreePreset _activePreset = _TreePreset.none;

  /// Memoised [_matchesPresetSubtree] results for the current (root, preset).
  ///
  /// Only directories are stored — a leaf is answered directly — which keeps
  /// the map a fraction of the tree size on file-heavy drives.
  final Map<DiskTreeNode, bool> _presetMatchCache =
      HashMap<DiskTreeNode, bool>.identity();

  static const int _largeFileThresholdBytes = 1024 * 1024 * 1024;
  static const int _installerThresholdBytes = 50 * 1024 * 1024;
  static const Set<String> _installerExtensions = <String>{
    '.dmg',
    '.pkg',
    '.xip',
    '.msi',
    '.exe',
    '.iso',
    '.msix',
    '.appx',
    '.msu',
    '.cab',
  };
  static const Set<String> _logAndCacheCategoryIds = <String>{
    'windows_temp',
    'browser_cache',
    'thumbnail_cache',
    'app_cache',
    'crash_dumps_logs',
    'dev_cache',
    'system_cache',
    'package_download_cache',
    'electron_cache',
  };
  bool _showGrowthOnly = false;
  bool _reviewMode = false; // when true, tree shows only selected items
  bool _isRefreshingNode = false;
  bool _isShowingCachedDiskScan = false;
  late final CleanerAppInsightsCubit _appInsightsCubit;
  StreamSubscription<CleanerAppInsightsState>? _appInsightsStateSub;
  final CleanerAppLeftoversCubit _appLeftoversCubit =
      CleanerAppLeftoversCubit();
  late final CleanerAppStorageCubit _appStorageCubit = CleanerAppStorageCubit(
    scanner: IsolateAppStorageScanner(installedApps: _smartCleanInstalledApps),
  );
  final CleanerMemoryCubit _memoryCubit = CleanerMemoryCubit();
  final FocusNode _memoryFocusNode = FocusNode(debugLabel: 'cleaner-memory');
  final FocusNode _appStorageFocusNode = FocusNode(
    debugLabel: 'cleaner-app-storage',
  );
  late final CleanerSmartCleanCubit _smartCleanCubit = CleanerSmartCleanCubit(
    scan: (onProgress) => _service.scanJunk(
      // The rules are per-user folders, not tied to a drive.
      drivePaths: const <String>[],
      categoryIds: _smartCleanCategoryIds,
      ruleFilter: (id, rule) =>
          CleanerCategories.byId(id)?.reviewOnly == true ||
          CleanerQuickClean.includesRule(id, rule),
      onProgress: onProgress,
    ),
    // Browsers and Explorer keep some caches open; skip those instead of
    // asking about each one. A snackbar reports the skipped count.
    clean: (items, onProgress) =>
        _cleanSelectedItems(items, onProgress, autoSkipFailures: true),
    cancelScan: _service.cancelActiveScan,
    installedApps: _smartCleanInstalledApps,
  );

  /// Installed apps for Smart Clean's "made by" labels, read once per screen.
  Future<List<InstalledAppInfo>>? _smartCleanAppsFuture;

  Future<List<InstalledAppInfo>> _smartCleanInstalledApps() =>
      _smartCleanAppsFuture ??= () async {
        if (kCbE2E) return const <InstalledAppInfo>[];
        final stopwatch = Stopwatch()..start();
        final List<InstalledAppInfo> apps;
        if (Platform.isWindows) {
          apps = (await _loadInstalledAppInventory()).apps;
        } else if (Platform.isMacOS ||
            // Widget tests on a Linux host keep the default (non-Linux)
            // target platform and must not read the host's app inventory.
            (Platform.isLinux &&
                defaultTargetPlatform == TargetPlatform.linux)) {
          apps = (await PosixAppInventoryLoader(
            environment: Map<String, String>.from(Platform.environment),
            operatingSystem: Platform.operatingSystem,
          ).load()).apps;
        } else {
          apps = const <InstalledAppInfo>[];
        }
        AppLogger.info(
          '[SmartClean] Installed apps loaded | count=${apps.length} | '
          'elapsedMs=${stopwatch.elapsedMilliseconds}',
        );
        // A failed read is retried on the next scan rather than kept.
        if (apps.isEmpty) _smartCleanAppsFuture = null;
        return apps;
      }();
  int _appLeftoversGeneration = 0;
  AppLeftoverDiscoveryJob? _appLeftoversDiscoveryJob;
  AppLeftoverMeasureJob? _appLeftoversJob;
  bool _leftoverScanIsDeep = false;
  // Hot status of the running leftover scan (stage + current folder). Kept
  // out of the cubit so a tick repaints only the status line, not the list.
  final ValueNotifier<AppLeftoverScanProgress?> _leftoverScanProgress =
      ValueNotifier<AppLeftoverScanProgress?>(null);
  String? _lastLoggedLeftoverStage;
  AppStorageReport? _appStorageReport;
  FullDiskScanResult? _lastDiskScanResult;
  List<CleanerFolderGrowth> _recentFolderGrowthList =
      const <CleanerFolderGrowth>[];

  /// Normalised growth path → entry, so tree rows look up their badge in O(1).
  final Map<String, CleanerFolderGrowth> _growthByPath =
      <String, CleanerFolderGrowth>{};

  /// Normalised growth paths plus every ancestor of them — the folders the
  /// growth filter keeps visible.
  final Set<String> _growthVisiblePaths = <String>{};

  List<CleanerFolderGrowth> get _recentFolderGrowth => _recentFolderGrowthList;

  set _recentFolderGrowth(List<CleanerFolderGrowth> folders) {
    _recentFolderGrowthList = folders;
    _growthByPath.clear();
    _growthVisiblePaths.clear();
    for (final growth in folders) {
      final path = CleanerPaths.key(growth.path);
      _growthByPath.putIfAbsent(path, () => growth);
      _growthVisiblePaths.add(path);
      for (var i = 1; i < path.length; i++) {
        if (path.codeUnitAt(i) == 0x5C) {
          _growthVisiblePaths.add(path.substring(0, i));
        }
      }
    }
  }

  FullDiskScanResult? _appInsightsScanResult;
  bool _isScanningAppInsights = false;

  /// macOS/Linux: the App storage scan feeds the Apps page.
  StreamSubscription<CleanerAppStorageState>? _appStorageSub;
  AppSpaceReport? _lastPosixAppReport;

  /// Installed apps listed on the Apps page before the scan measures them.
  List<InstalledAppInfo> _posixInventory = const [];

  /// The Apps page shows [_posixInventory] alone: no size is measured yet.
  bool _showsPosixAppListOnly = false;
  Map<String, AppUsageEvidence> _posixUsage = const {};
  bool _posixUsageRequested = false;
  final ValueNotifier<FullDiskScanProgress?> _appInsightsProgressListenable =
      ValueNotifier<FullDiskScanProgress?>(null);
  _CleanerSubFeature _activeSubFeature = _initialSubFeature;
  final ValueNotifier<_CleanerSubFeature> _subFeatureListenable =
      ValueNotifier<_CleanerSubFeature>(_initialSubFeature);
  bool _appInsightsSharedWithAgent = false;

  // Agent activity (when CB Agent triggers scan_disk_junk from AI panel)
  StreamSubscription<DiskCleanerAgentActivity>? _agentActivitySub;
  bool _agentScanning = false;
  String _agentStatus = '';
  int _agentItemsFound = 0;
  int _agentBytesFound = 0;
  String _agentCurrentPath = '';

  /// Scroll controller for the flat tree list. Needed so keyboard navigation
  /// can keep the focused row on screen; rows use a fixed 28px extent.
  final ScrollController _treeScrollController = ScrollController();

  static const double _treeRowExtent = 28;

  final FocusNode _resultsFocusNode = FocusNode(debugLabel: 'cbCleanerResults');
  final FocusNode _appsFocusNode = FocusNode(debugLabel: 'cbCleanerApps');
  final FocusNode _leftoversFocusNode = FocusNode(
    debugLabel: 'cbCleanerLeftovers',
  );
  final FocusNode _smartCleanFocusNode = FocusNode(
    debugLabel: 'cbCleanerSmartClean',
  );

  bool get _showsAppInsightsData =>
      _activeSubFeature == _CleanerSubFeature.appInsights;

  @override
  void initState() {
    super.initState();
    if (_usesPosixAppInsights) {
      _appStorageSub = _appStorageCubit.stream.listen(_onAppStorageState);
    }
    _scanCoordinator = CleanerScanCoordinator(
      cachedResultFor: _service.cachedFullScanResult,
      startFullDiskScan: (drivePath) =>
          _service.scanFullDisk(drivePath: drivePath),
    );
    _appInsightsCubit = CleanerAppInsightsCubit();
    _appInsightsStateSub = _appInsightsCubit.stream.listen((state) {
      if (!mounted) return;
      _publishCleanerScanContext();
    });
    _loadSetup();
    _driveChangesSub = _service.driveChanges.listen(
      (_) => unawaited(_refreshDrives()),
      onError: (Object error) => debugPrint('Cleaner volume events: $error'),
    );
    // Read ahead so Smart Clean's scan never waits on the registry.
    if (_hasSmartClean) unawaited(_smartCleanInstalledApps());
    _agentActivitySub = _service.agentActivityStream.listen(_onAgentActivity);
  }

  @override
  void dispose() {
    _driveRefreshGeneration++;
    _driveChangesSub?.cancel();
    if (_isScanningFullDisk) {
      _service.cancelFullDiskScan();
    }
    _diskScanGeneration++;
    _appInsightsGeneration++;
    _appLeftoversGeneration++;
    _appLeftoversDiscoveryJob?.cancel();
    _appLeftoversJob?.cancel();
    _agentActivitySub?.cancel();
    _agentReviewStateSub?.cancel();
    _agentReviewPercent.dispose();
    _appInsightsStateSub?.cancel();
    _appStorageSub?.cancel();
    _appInsightsCubit.close();
    _appLeftoversCubit.close();
    _leftoverScanProgress.dispose();
    _appStorageCubit.close();
    _appStorageFocusNode.dispose();
    _memoryCubit.close();
    _memoryFocusNode.dispose();
    _smartCleanCubit.close();
    if (_publishedCleanerContextTabId != null) {
      _service.clearCleanerScanContext(_publishedCleanerContextTabId!);
    }
    _chartUpdateTimer?.cancel();
    _selectedTreePathListenable.dispose();
    _focusedTreePathListenable.dispose();
    _cancelDiskProgressContextPublication();
    _diskProgressListenable.dispose();
    _appInsightsProgressListenable.dispose();
    _subFeatureListenable.dispose();
    _cancelPendingCleanProgress();
    _cleanProgress.dispose();
    _treeScrollController.dispose();
    _resultsFocusNode.dispose();
    _appsFocusNode.dispose();
    _leftoversFocusNode.dispose();
    _smartCleanFocusNode.dispose();
    super.dispose();
  }

  void _onAgentActivity(DiskCleanerAgentActivity event) {
    if (!mounted) return;
    // Only apply when this screen is in the active tab AND the AI panel
    // is open inside the SAME tab as the one that triggered the scan.
    final tabState = context.read<TabManagerBloc>().state;
    final activeTab = tabState.activeTab;
    if (activeTab == null) return;
    if (widget.tabId != null && widget.tabId != activeTab.id) return;
    if (activeTab.path != '#cb-agent-cleaner') return;

    final controller = AiPanelScope.maybeOf(context);
    final panelTabId = controller?.ownerTabId;
    if (panelTabId == null || panelTabId != activeTab.id) return;
    if (event.ownerTabId != null && event.ownerTabId != activeTab.id) {
      return;
    }

    switch (event.type) {
      case DiskCleanerAgentActivityType.scanStarted:
        setState(() {
          _agentScanning = true;
          _agentStatus = event.message;
          _agentItemsFound = 0;
          _agentBytesFound = 0;
          _agentCurrentPath = '';
        });
        _publishCleanerScanContext();
        break;
      case DiskCleanerAgentActivityType.scanProgress:
        setState(() {
          _agentScanning = true;
          _agentStatus = event.message;
          _agentItemsFound = event.itemsFound;
          _agentBytesFound = event.bytesFound;
          _agentCurrentPath = event.currentPath;
        });
        _publishCleanerScanContext();
        break;
      case DiskCleanerAgentActivityType.scanDone:
        setState(() {
          _agentScanning = false;
          _agentStatus = '';
          _agentCurrentPath = '';
        });
        _publishCleanerScanContext();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context)!.diskCleanerAgentFoundJunk(
                event.itemsFound,
                _fmt(event.bytesFound),
              ),
            ),
          ),
        );
        break;
      case DiskCleanerAgentActivityType.scanFailed:
        setState(() {
          _agentScanning = false;
          _agentStatus = '';
          _agentCurrentPath = '';
        });
        _publishCleanerScanContext();
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(event.message)));
        break;
    }
  }

  Future<void> _loadSetup() async {
    if (kCbE2E) {
      _drives = const [
        DriveSpace(
          path: 'C:\\',
          label: 'System',
          totalBytes: 512 * 1024 * 1024 * 1024,
          freeBytes: 184 * 1024 * 1024 * 1024,
        ),
        DriveSpace(
          path: 'D:\\',
          label: 'Data',
          totalBytes: 1024 * 1024 * 1024 * 1024,
          freeBytes: 640 * 1024 * 1024 * 1024,
        ),
      ];
      _selectedDrive = _drives.first.path;
      _appInsightsDrive = _defaultDrivePath(_drives);
      _aiAvailable = true;
      _seedE2EResultsDemo();
      if (mounted) setState(() {});
      return;
    }

    await _refreshDrives();
    if (!mounted) return;
    await _loadLastScanSummaries();
    _aiAvailable = await _hasUsableAi();
    if (mounted) setState(() {});
    if (_showsAppInsightsData &&
        _appInsightsCubit.state.status == CleanerAppInsightsStatus.idle) {
      unawaited(_startAppInsightsScan());
    }
  }

  Future<void> _refreshDrives() async {
    final generation = ++_driveRefreshGeneration;
    try {
      final drives = await _service.getDriveSpace();
      if (!mounted || generation != _driveRefreshGeneration) return;
      setState(() {
        _drives = drives;
        // A mount event must not switch the target of an active scan/results.
        if (_phase == _Phase.setup &&
            !_isScanningFullDisk &&
            !drives.any((drive) => drive.path == _selectedDrive)) {
          _selectedDrive = _mostPressuredDrivePath(drives);
        }
        if (_appInsightsDrive == null ||
            (!_showsAppInsightsData &&
                !drives.any((drive) => drive.path == _appInsightsDrive))) {
          _appInsightsDrive = _defaultDrivePath(drives);
        }
      });
    } catch (error) {
      debugPrint('Unable to refresh Cleaner drives: $error');
    }
  }

  /// CB Agent runs on an enabled cloud provider or an installed local model
  /// (AiAgentBloc merges both), so either one enables the agent actions here.
  static Future<bool> _hasUsableAi() async {
    final getIt = GetIt.instance;
    try {
      if (getIt.isRegistered<LocalAiAdvisorService>() &&
          getIt<LocalAiAdvisorService>().getInstalledModels().isNotEmpty) {
        return true;
      }
    } catch (_) {}
    try {
      return await getIt<AiProviderService>().hasConfiguredProvider;
    } catch (_) {
      return false;
    }
  }

  Future<void> _loadLastScanSummaries() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final service = CleanerLastScanService(preferences);
      for (final drive in _drives) {
        final summary = service.read(drive.path);
        if (summary != null) {
          _lastScanSummaries[_normalizedDriveKey(drive.path)] = summary;
        }
      }
    } catch (error) {
      debugPrint('Unable to read Cleaner last scan summaries: $error');
    }
  }

  CleanerLastScanSummary? _lastScanFor(String? drivePath) {
    if (drivePath == null) return null;
    return _lastScanSummaries[_normalizedDriveKey(drivePath)];
  }

  /// Fraction of the drive already in use, 0..1. Used to colour the capacity
  /// bars so the drive that actually needs attention is obvious at a glance.
  static double _driveUsedFraction(DriveSpace drive) {
    if (drive.totalBytes <= 0) return 0;
    return (drive.usedBytes / drive.totalBytes).clamp(0.0, 1.0);
  }

  /// Picks the drive under the most space pressure rather than always
  /// defaulting to the system drive — that is almost always the one the user
  /// opened the Cleaner for.
  String? _mostPressuredDrivePath(List<DriveSpace> drives) {
    if (drives.isEmpty) return null;
    DriveSpace? best;
    var bestFraction = -1.0;
    for (final drive in drives) {
      if (drive.totalBytes <= 0) continue;
      final fraction = _driveUsedFraction(drive);
      if (fraction > bestFraction) {
        bestFraction = fraction;
        best = drive;
      }
    }
    // Only override the system-drive default when a drive is genuinely tight.
    if (best != null && bestFraction >= 0.85) return best.path;
    return _defaultDrivePath(drives);
  }

  String? _defaultDrivePath(List<DriveSpace> drives) {
    if (drives.isEmpty) return null;
    final systemDrive = Platform.environment['SystemDrive'];
    if (systemDrive != null && systemDrive.isNotEmpty) {
      final normalized = systemDrive.endsWith('\\')
          ? systemDrive.toUpperCase()
          : '$systemDrive\\'.toUpperCase();
      for (final drive in drives) {
        final path = drive.path.endsWith('\\')
            ? drive.path.toUpperCase()
            : '${drive.path}\\'.toUpperCase();
        if (path == normalized) return drive.path;
      }
    }
    return drives.first.path;
  }

  Map<String, String> get _appInsightsEnvironment {
    if (!kCbE2E) return Platform.environment;
    return const <String, String>{
      'SYSTEMDRIVE': r'C:',
      'LOCALAPPDATA': r'C:\Users\ngtan\AppData\Local',
      'APPDATA': r'C:\Users\ngtan\AppData\Roaming',
      'PROGRAMDATA': r'C:\ProgramData',
    };
  }

  void _seedE2EResultsDemo() {
    final root = DiskTreeNode(
      name: 'C:\\',
      fullPath: 'C:\\',
      sizeBytes: 128 * 1024 * 1024 * 1024,
      fileCount: 186420,
      isExpanded: true,
      children: [
        DiskTreeNode(
          name: 'Users',
          fullPath: 'C:\\Users',
          sizeBytes: 54 * 1024 * 1024 * 1024,
          fileCount: 84210,
          isExpanded: true,
          children: [
            DiskTreeNode(
              name: 'ngtan',
              fullPath: 'C:\\Users\\ngtan',
              sizeBytes: 37 * 1024 * 1024 * 1024,
              fileCount: 51240,
              isExpanded: true,
              children: [
                DiskTreeNode(
                  name: 'AppData',
                  fullPath: 'C:\\Users\\ngtan\\AppData',
                  sizeBytes: 14 * 1024 * 1024 * 1024,
                  fileCount: 26100,
                  isExpanded: true,
                  children: [
                    DiskTreeNode(
                      name: 'Temp',
                      fullPath: 'C:\\Users\\ngtan\\AppData\\Local\\Temp',
                      sizeBytes: 6 * 1024 * 1024 * 1024,
                      fileCount: 14820,
                      junkCategoryId: 'windows_temp',
                    ),
                    DiskTreeNode(
                      name: 'GPUCache',
                      fullPath:
                          'C:\\Users\\ngtan\\AppData\\Local\\Google\\Chrome\\User Data\\Default\\GPUCache',
                      sizeBytes: 1200 * 1024 * 1024,
                      fileCount: 3420,
                      junkCategoryId: 'browser_cache',
                    ),
                    DiskTreeNode(
                      name: 'Code Cache',
                      fullPath:
                          'C:\\Users\\ngtan\\AppData\\Local\\Microsoft\\Edge\\User Data\\Default\\Code Cache',
                      sizeBytes: 860 * 1024 * 1024,
                      fileCount: 1880,
                      junkCategoryId: 'browser_cache',
                    ),
                  ],
                ),
                DiskTreeNode(
                  name: 'Downloads',
                  fullPath: 'C:\\Users\\ngtan\\Downloads',
                  sizeBytes: 8 * 1024 * 1024 * 1024,
                  fileCount: 2740,
                ),
              ],
            ),
          ],
        ),
        DiskTreeNode(
          name: 'Windows',
          fullPath: 'C:\\Windows',
          sizeBytes: 29 * 1024 * 1024 * 1024,
          fileCount: 62100,
          isExpanded: true,
          children: [
            DiskTreeNode(
              name: 'SoftwareDistribution',
              fullPath: 'C:\\Windows\\SoftwareDistribution\\Download',
              sizeBytes: 4200 * 1024 * 1024,
              fileCount: 940,
              junkCategoryId: 'windows_update_cache',
            ),
            DiskTreeNode(
              name: 'Prefetch',
              fullPath: 'C:\\Windows\\Prefetch',
              sizeBytes: 380 * 1024 * 1024,
              fileCount: 512,
              junkCategoryId: 'prefetch',
            ),
          ],
        ),
        DiskTreeNode(
          name: r'$Recycle.Bin',
          fullPath: r'C:\$Recycle.Bin',
          sizeBytes: 3100 * 1024 * 1024,
          fileCount: 126,
          junkCategoryId: 'recycle_bin',
        ),
      ],
    );

    final evaluatedAt = DateTime(2026, 8);
    final appReport = AppStorageReport(
      drivePath: r'C:\',
      generatedAt: evaluatedAt,
      isPartial: true,
      warnings: const <String>[
        'E2E fixture: one protected folder could not be measured.',
      ],
      apps: <AppStorageProfile>[
        AppStorageProfile(
          app: const InstalledAppInfo(
            id: 'win32:google-chrome',
            displayName: 'Google Chrome',
            publisher: 'Google LLC',
            version: '126.0',
            source: InstalledAppSource.win32,
            installLocation: r'C:\Program Files\Google\Chrome',
            displayIconPath:
                r'C:\Program Files\Google\Chrome\Application\chrome.exe',
          ),
          usage: AppUsageEvidence(
            lastOpenedAt: DateTime(2025, 12, 1),
            source: AppUsageSource.userAssist,
            confidence: UsageEvidenceConfidence.high,
          ),
          entries: const <AppStorageEntry>[
            AppStorageEntry(
              path:
                  r'C:\Users\ngtan\AppData\Local\Google\Chrome\User Data\Default\GPUCache',
              kind: AppStorageKind.cache,
              sizeBytes: 1200 * 1024 * 1024,
              measurementQuality: MeasurementQuality.measured,
              attributionConfidence: AttributionConfidence.confirmed,
              categoryId: 'browser_cache',
              isCleanable: true,
            ),
          ],
        ),
        const AppStorageProfile(
          app: InstalledAppInfo(
            id: 'win32:microsoft-edge',
            displayName: 'Microsoft Edge',
            publisher: 'Microsoft Corporation',
            version: '126.0',
            source: InstalledAppSource.win32,
            installLocation: r'C:\Program Files (x86)\Microsoft\Edge',
          ),
          entries: <AppStorageEntry>[
            AppStorageEntry(
              path:
                  r'C:\Users\ngtan\AppData\Local\Microsoft\Edge\User Data\Default\Code Cache',
              kind: AppStorageKind.cache,
              sizeBytes: 860 * 1024 * 1024,
              measurementQuality: MeasurementQuality.measured,
              attributionConfidence: AttributionConfidence.confirmed,
              categoryId: 'browser_cache',
              isCleanable: true,
            ),
          ],
        ),
        const AppStorageProfile(
          app: InstalledAppInfo(
            id: 'msix:spotifyab.spotifymusic_zpdnekdrzrea0',
            displayName: 'Spotify Music',
            publisher: 'Spotify AB',
            version: '1.2.40',
            source: InstalledAppSource.msix,
            packageFamilyName: 'SpotifyAB.SpotifyMusic_zpdnekdrzrea0',
            estimatedSizeBytes: 6200 * 1024 * 1024,
          ),
        ),
      ],
      sharedOrUnattributed: const <AppStorageEntry>[
        AppStorageEntry(
          path: r'C:\Users\ngtan\Downloads',
          kind: AppStorageKind.shared,
          sizeBytes: 8 * 1024 * 1024 * 1024,
          measurementQuality: MeasurementQuality.measured,
          attributionConfidence: AttributionConfidence.shared,
        ),
      ],
    );

    final scanResult = FullDiskScanResult(root: root, duration: Duration.zero);

    setState(() {
      _phase = _Phase.results;
      _isScanningFullDisk = false;
      _rootNode = root;
      _selectedNode = root.children.first;
      _chartNode = root.children.first;
      _selectedTreeTargets.clear();
      _selectedTreePaths.clear();
      _publishTreeSelection();
      _selectionAnchorPath = root.children.first.fullPath;
      _showCleanableOnly = false;
      _showGrowthOnly = false;
      _cachedFlatRoot = null;
      _flatRowsValid = false;
      _appStorageReport = appReport;
      _lastDiskScanResult = scanResult;
      _appInsightsScanResult = scanResult;
      _recentFolderGrowth = const <CleanerFolderGrowth>[
        CleanerFolderGrowth(
          path: r'C:\Users\ngtan\Downloads',
          previousSizeBytes: 6 * 1024 * 1024 * 1024,
          currentSizeBytes: 8 * 1024 * 1024 * 1024,
        ),
        CleanerFolderGrowth(
          path:
              r'C:\Users\ngtan\AppData\Local\Google\Chrome\User Data\Default\GPUCache',
          previousSizeBytes: 500 * 1024 * 1024,
          currentSizeBytes: 1700 * 1024 * 1024,
        ),
      ];
    });
    _appInsightsCubit.setReport(appReport, evaluatedAt: evaluatedAt);
  }

  void _clearCleanupSelection(DiskTreeNode? root) {
    _agentInspectingNode = null;
    _agentReviewedItems.clear();
    _agentCheckedTargets.clear();
    DiskTreeSelection.setAllCleanableChecked(root, false);
    for (final target in _selectedTreeTargets) {
      target.isSelectedForDeletion = false;
    }
    _selectedTreeTargets.clear();
    _selectedTreePaths.clear();
    _reviewVisibleTreePaths.clear();
    _pendingCleanItems = [];
    _pendingCleanBytes = 0;
    _reviewMode = false;
    _service.pendingCleanupItems = const <JunkItem>[];
    _service.pendingCleanupBytes = 0;
    _selectedTreePathListenable.value = const <String>{};
  }

  void _showCachedDiskScan(FullDiskScanResult result) {
    _diskScanGeneration++;
    _cancelDiskProgressContextPublication();
    _diskProgressListenable.value = null;
    _clearCleanupSelection(result.root);
    setState(() {
      _phase = _Phase.results;
      _isScanningFullDisk = false;
      _isShowingCachedDiskScan = true;
      _rootNode = result.root;
      _selectedNode = result.root;
      _chartNode = result.root;
      _aggregateCacheRoot = result.root;
      _cachedJunkBytes = result.junkBytes ?? result.root.junkBytes;
      _cachedCleanableCount =
          result.cleanableCount ?? _countCleanableNodes(result.root);
      _lastDiskScanResult = result;
      _selectionAnchorPath = null;
      _showCleanableOnly = false;
      _showGrowthOnly = false;
      _recentFolderGrowth = const <CleanerFolderGrowth>[];
      _cachedFlatRoot = null;
      _flatRowsValid = false;
      _appInsightsSharedWithAgent = false;
    });
    _publishTreeSelection();
  }

  Future<void> _startScan({bool forceRefresh = false}) async {
    if (_selectedDrive == null || _isScanningAppInsights) return;
    // Recover from a scan the service still considers active while this screen
    // is not tracking one (a previous run that failed, or a screen that was
    // disposed mid-scan). Without this the service rejects every new scan.
    if (_service.isFullScanning && !_isScanningFullDisk) {
      _service.cancelFullDiskScan();
    }
    final drive = _selectedDrive!;
    final driveRoot = normalizeCleanerDriveRoot(drive);
    if (!forceRefresh) {
      final cachedResult = _scanCoordinator.cachedSetupResult(driveRoot);
      if (cachedResult != null) {
        _showCachedDiskScan(cachedResult);
        return;
      }
    }
    final cachedResult = _scanCoordinator.cachedSetupResult(driveRoot);
    final cachedRoot = cachedResult?.root;
    final diskScanGeneration = ++_diskScanGeneration;
    _cancelDiskProgressContextPublication();
    _diskProgressListenable.value = null;
    _clearCleanupSelection(cachedRoot ?? _rootNode);
    setState(() {
      // Show the TreeSize layout immediately. The tree is populated when the
      // scan completes, while progress is shown inline in the same view.
      _phase = _Phase.results;
      _isScanningFullDisk = true;
      _isShowingCachedDiskScan = false;
      _rootNode =
          cachedRoot ??
          DiskTreeNode(name: driveRoot, fullPath: driveRoot, isExpanded: true);
      _selectedNode = _rootNode;
      _chartNode = _rootNode;
      _selectedTreeTargets.clear();
      _selectedTreePaths.clear();
      _publishTreeSelection();
      _selectionAnchorPath = null;
      _appInsightsSharedWithAgent = false;
      _showGrowthOnly = false;
      _recentFolderGrowth = const <CleanerFolderGrowth>[];
    });

    try {
      final handle = await _scanCoordinator.forceRefresh(driveRoot);
      handle.progress.listen((p) {
        if (mounted && diskScanGeneration == _diskScanGeneration) {
          // Keep the visible root counters moving while the full tree is
          // still being built inside the isolate. The notifier below updates
          // only the progress-aware sections that display these counters.
          if (!p.isIncremental) {
            _rootNode?.sizeBytes = p.bytesScanned;
            _rootNode?.fileCount = p.filesScanned;
          }
          _diskProgressListenable.value = p;
          _scheduleDiskProgressContextPublication();
        }
      });
      handle.treeSnapshots.listen((root) {
        if (!mounted || diskScanGeneration != _diskScanGeneration) {
          return;
        }
        if (!identical(_rootNode, root)) {
          final expandedPaths = _collectExpandedPaths(_rootNode);
          _applyExpandedPaths(root, expandedPaths);
        }
        setState(() {
          _rootNode = root;
          _selectedNode = root;
          _chartNode = root;
          _selectedTreeTargets.clear();
          _selectedTreePaths.clear();
          _publishTreeSelection();
          _selectionAnchorPath = null;
          _cachedFlatRoot = null;
          _flatRowsValid = false;
        });
      });
      final result = await handle.future;
      if (mounted && diskScanGeneration == _diskScanGeneration) {
        _cancelDiskProgressContextPublication();
        // A clean cached completion returns the exact cached root instance.
        // It already has the current expansion state, so walking it just to
        // write the same booleans back can freeze the UI on large trees.
        if (!identical(_rootNode, result.root)) {
          final expandedPaths = _collectExpandedPaths(_rootNode);
          _applyExpandedPaths(result.root, expandedPaths);
        }
        setState(() {
          _isScanningFullDisk = false;
          _isShowingCachedDiskScan = false;
          _rootNode = result.root;
          _selectedNode = result.root;
          _chartNode = result.root;
          _phase = _Phase.results;
          _selectedTreeTargets.clear();
          _selectedTreePaths.clear();
          _publishTreeSelection();
          _selectionAnchorPath = null;
          _cachedFlatRoot = null;
          _flatRowsValid = false;
          _lastDiskScanResult = result;
          _aggregateCacheRoot = result.root;
          _cachedJunkBytes = result.junkBytes ?? result.root.junkBytes;
          _cachedCleanableCount =
              result.cleanableCount ?? _countCleanableNodes(result.root);
        });
        _diskProgressListenable.value = null;
        _publishCleanerScanContext();
        unawaited(_updateFolderGrowthHistory(result, diskScanGeneration));
        unawaited(_recordLastScanSummary(drive, result));
        if (_showsAppInsightsData &&
            _appStorageReport == null &&
            !_isScanningAppInsights) {
          unawaited(_startAppInsightsScan());
        }
      }
    } catch (e) {
      if (mounted && diskScanGeneration == _diskScanGeneration) {
        _cancelDiskProgressContextPublication();
        _diskProgressListenable.value = null;
        setState(() {
          _isScanningFullDisk = false;
          _isShowingCachedDiskScan = false;
          _phase = _Phase.setup;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context)!.diskCleanerScanFailedMsg('$e'),
            ),
          ),
        );
        if (_showsAppInsightsData &&
            _appStorageReport == null &&
            !_isScanningAppInsights) {
          unawaited(_startAppInsightsScan());
        }
      }
    }
  }

  void _returnToDriveSetup() {
    if (_isScanningFullDisk) {
      _service.cancelFullDiskScan();
      _diskScanGeneration++;
    }
    _cancelDiskProgressContextPublication();
    _diskProgressListenable.value = null;
    _appInsightsSharedWithAgent = false;
    setState(() {
      _phase = _Phase.setup;
      _isScanningFullDisk = false;
      _isShowingCachedDiskScan = false;
      _reviewMode = false;
      _rootNode = null;
      _selectedNode = null;
      _chartNode = null;
      _selectedTreeTargets.clear();
      _selectedTreePaths.clear();
      _publishTreeSelection();
      _selectionAnchorPath = null;
      _cachedFlatRoot = null;
      _flatRowsValid = false;
    });
    unawaited(_refreshDrives());
  }

  /// Persists a one-line summary of this scan so the setup screen can show
  /// what the previous run found instead of an empty placeholder.
  Future<void> _recordLastScanSummary(
    String drivePath,
    FullDiskScanResult result,
  ) async {
    try {
      final root = result.root;
      DriveSpace? drive;
      for (final candidate in _drives) {
        if (candidate.path == drivePath) {
          drive = candidate;
          break;
        }
      }
      final summary = CleanerLastScanSummary(
        drivePath: drivePath,
        scannedAt: DateTime.now(),
        totalBytes: root.sizeBytes,
        fileCount: root.fileCount,
        junkBytes: result.junkBytes ?? root.junkBytes,
        cleanableCount: result.cleanableCount ?? _countCleanableNodes(root),
        freeBytes: drive?.freeBytes ?? 0,
      );
      final preferences = await SharedPreferences.getInstance();
      await CleanerLastScanService(preferences).write(summary);
      if (!mounted) return;
      setState(
        () => _lastScanSummaries[_normalizedDriveKey(drivePath)] = summary,
      );
    } catch (error) {
      debugPrint('Unable to record Cleaner last scan summary: $error');
    }
  }

  static String _normalizedDriveKey(String drivePath) {
    return CleanerPaths.key(drivePath);
  }

  Future<void> _updateFolderGrowthHistory(
    FullDiskScanResult result,
    int diskScanGeneration,
  ) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final comparison = await CleanerGrowthHistoryService(
        preferences,
      ).compareAndStore(result);
      if (!mounted || diskScanGeneration != _diskScanGeneration) return;
      setState(() {
        _recentFolderGrowth = comparison.folders;
        if (_showGrowthOnly && _recentFolderGrowth.isEmpty) {
          _showGrowthOnly = false;
        } else if (_showGrowthOnly && _rootNode != null) {
          _expandGrowthAncestors(_rootNode!);
        }
        _flatRowsValid = false;
      });
    } catch (error) {
      debugPrint('Unable to update Cleaner folder growth history: $error');
    }
  }

  Future<InstalledAppInventoryResult> _loadInstalledAppInventory({
    void Function(InstalledAppInventoryResult snapshot)? onSnapshot,
  }) async {
    try {
      return await _appInventoryService.loadInventory(onSnapshot: onSnapshot);
    } catch (error) {
      return InstalledAppInventoryResult(
        apps: const <InstalledAppInfo>[],
        warnings: <String>['Installed app inventory failed: $error'],
        isPartial: true,
      );
    }
  }

  Future<void> _startAppInsightsScan({bool refresh = false}) async {
    if (_usesPosixAppInsights) {
      _startPosixAppInsights(refresh: refresh);
      return;
    }
    if (_isScanningAppInsights || _isScanningFullDisk) return;
    final scanDrive = _appInsightsDrive ?? _defaultDrivePath(_drives);
    if (scanDrive == null) return;
    final generation = ++_appInsightsGeneration;
    bool isCurrent() => mounted && generation == _appInsightsGeneration;
    _appInsightsSharedWithAgent = false;
    if (_appStorageReport == null) _appInsightsCubit.setLoading();
    setState(() => _isScanningAppInsights = true);
    _publishCleanerScanContext();
    try {
      // Apps must not wait for a recursive full-drive scan. Each inventory
      // source publishes a usable list as soon as it answers.
      final inventory = await _loadInstalledAppInventory(
        onSnapshot: (snapshot) {
          if (!isCurrent()) return;
          _publishAppInsightsReport(
            _appStorageAnalyzer.inventoryReport(
              drivePath: scanDrive,
              inventory: snapshot,
              environment: _appInsightsEnvironment,
            ),
          );
        },
      );
      if (!isCurrent()) return;
      _publishAppInsightsReport(
        _appStorageAnalyzer.inventoryReport(
          drivePath: scanDrive,
          inventory: inventory,
          environment: _appInsightsEnvironment,
        ),
      );
      final evidence = await _loadAppInsightsEvidence(inventory).timeout(
        const Duration(seconds: 2),
        onTimeout: () => _AppInsightsEvidence(
          inventory: inventory,
          usageByAppId: const {},
          warnings: [...inventory.warnings, 'App usage information timed out.'],
          isPartial: true,
        ),
      );
      if (!isCurrent()) return;
      final quickReport = _appStorageAnalyzer.inventoryReport(
        drivePath: scanDrive,
        inventory: InstalledAppInventoryResult(
          apps: inventory.apps,
          warnings: evidence.warnings,
          isPartial: evidence.isPartial,
        ),
        environment: _appInsightsEnvironment,
        usageByAppId: evidence.usageByAppId,
      );
      // Reuse measured data only when the user already scanned Disk usage.
      // Refreshing Apps never starts another full-disk walk.
      final cached = _lastDiskScanResult;
      _appInsightsScanResult =
          cached != null && _isSameDriveRoot(cached.root.fullPath, scanDrive)
          ? cached
          : null;
      final report = _appInsightsScanResult == null
          ? quickReport
          : await _analyzeAppInsightsReport(
              result: _appInsightsScanResult!,
              evidence: evidence,
            ).timeout(const Duration(seconds: 3), onTimeout: () => quickReport);
      if (!isCurrent()) return;
      _publishAppInsightsReport(report);
    } catch (error) {
      if (!isCurrent()) return;
      if (_appStorageReport == null) _appInsightsCubit.setError('$error');
    } finally {
      if (isCurrent()) {
        setState(() => _isScanningAppInsights = false);
      }
    }
  }

  void _cancelAppInsightsScan() {
    if (_usesPosixAppInsights) {
      _appStorageCubit.cancel();
      return;
    }
    if (!_isScanningAppInsights) return;
    _appInsightsGeneration++;
    _appInsightsSharedWithAgent = false;
    // Keep the usable apps already loaded, including their uninstall actions.
    if (_appStorageReport == null) _appInsightsCubit.clear();
    setState(() => _isScanningAppInsights = false);
    _publishCleanerScanContext();
  }

  bool _isSameDriveRoot(String left, String right) {
    final normalizedLeft = CleanerPaths.key(left);
    final normalizedRight = CleanerPaths.key(right);
    return normalizedLeft == normalizedRight;
  }

  Future<_AppInsightsEvidence> _loadAppInsightsEvidence(
    InstalledAppInventoryResult inventory,
  ) async {
    var usageByAppId = const <String, AppUsageEvidence>{};
    var usageIsPartial = false;
    final warnings = <String>[...inventory.warnings];
    try {
      usageByAppId = await _appInventoryService.loadUsageEvidence(
        inventory.apps,
      );
      warnings.addAll(_appInventoryService.lastUsageWarnings);
      usageIsPartial = _appInventoryService.lastUsageWarnings.isNotEmpty;
    } catch (error) {
      usageIsPartial = true;
      warnings.add('App usage evidence could not be read: $error');
    }
    return _AppInsightsEvidence(
      inventory: inventory,
      usageByAppId: usageByAppId,
      warnings: warnings,
      isPartial: inventory.isPartial || usageIsPartial,
    );
  }

  Future<AppStorageReport> _analyzeAppInsightsReport({
    required FullDiskScanResult result,
    required _AppInsightsEvidence evidence,
  }) {
    return compute(
      _analyzeAppInsightsInBackground,
      _AppInsightsAnalysisRequest(
        scanResult: result,
        evidence: evidence,
        environment: Map<String, String>.from(_appInsightsEnvironment),
      ),
    );
  }

  /// Shows the App storage results on the Apps page, starting that scan
  /// unless it has results already (or [refresh] asks for new ones).
  void _startPosixAppInsights({required bool refresh}) {
    final storage = _appStorageCubit.state;
    final report = storage.report;
    if (storage.status == CleanerAppStorageStatus.scanning) {
      // Started from App storage: show what it has measured so far.
      if (report != null) {
        _publishPosixAppInsights(report);
      } else if (_appStorageReport == null) {
        _appInsightsCubit.setLoading();
        unawaited(_listPosixApps());
      }
      return;
    }
    if (!refresh && report != null) {
      _publishPosixAppInsights(report);
      return;
    }
    if (_appStorageReport == null) _appInsightsCubit.setLoading();
    if (refresh) _posixUsageRequested = false;
    unawaited(_appStorageCubit.scan());
    unawaited(_listPosixApps());
  }

  /// Lists the installed apps on the Apps page right away, sizes unknown;
  /// the scan's partial reports fill the sizes in. Spotlight's last-used
  /// dates are read meanwhile.
  Future<void> _listPosixApps() async {
    final List<InstalledAppInfo> apps;
    try {
      apps = await _smartCleanInstalledApps();
    } catch (error) {
      debugPrint('Cleaner installed apps: $error');
      return;
    }
    if (!mounted || apps.isEmpty) return;
    _posixInventory = apps;
    if (!_posixUsageRequested &&
        defaultTargetPlatform == TargetPlatform.macOS) {
      _posixUsageRequested = true;
      unawaited(_loadMacAppUsage(apps));
    }
    final storage = _appStorageCubit.state;
    final measured = storage.report;
    if (measured != null) {
      // A partial report beat the list here: add the apps it lacks.
      if (!measured.complete) _publishPosixAppInsights(measured);
      return;
    }
    // A failed or cancelled scan says so itself; a refresh keeps the
    // previous sizes until new ones arrive.
    if (!storage.isMeasuring || _appStorageReport != null) return;
    _publishPosixAppList();
  }

  void _publishPosixAppList() {
    _publishAppInsightsReport(
      AppSpaceInsights.toAppStorageReport(
        AppSpaceReport(entries: const [], generatedAt: DateTime.now()),
        usageByAppId: _posixUsage,
        isPartial: false,
        pendingApps: _posixInventory,
      ),
    );
    _showsPosixAppListOnly = true;
  }

  void _onAppStorageState(CleanerAppStorageState state) {
    if (!mounted) return;
    final scanning = state.status == CleanerAppStorageStatus.scanning;
    final scanningChanged = scanning != _isScanningAppInsights;
    if (scanningChanged) {
      setState(() => _isScanningAppInsights = scanning);
      _publishCleanerScanContext();
    }
    final report = state.report;
    if (report == null) {
      if (state.status == CleanerAppStorageStatus.failure &&
          _appStorageReport == null) {
        _appInsightsCubit.setError(state.errorMessage ?? '');
      }
      return;
    }
    // Progress ticks keep the same report; publish new ones, and again when
    // the scan stops (a cancelled scan leaves a partial report).
    if (!identical(report, _lastPosixAppReport) || scanningChanged) {
      _publishPosixAppInsights(report);
    }
    if (report.complete &&
        !_posixUsageRequested &&
        defaultTargetPlatform == TargetPlatform.macOS) {
      _posixUsageRequested = true;
      unawaited(
        _loadMacAppUsage([for (final entry in report.entries) entry.app]),
      );
    }
  }

  void _publishPosixAppInsights(AppSpaceReport report) {
    _lastPosixAppReport = report;
    _showsPosixAppListOnly = false;
    _publishAppInsightsReport(
      AppSpaceInsights.toAppStorageReport(
        report,
        usageByAppId: _posixUsage,
        isPartial: !report.complete && !_appStorageCubit.state.isMeasuring,
        // Until the bundles are measured, some apps have no size yet.
        pendingApps: report.complete ? const [] : _posixInventory,
      ),
    );
  }

  /// Spotlight's last-used dates for the Apps page's "not opened" filter.
  Future<void> _loadMacAppUsage(List<InstalledAppInfo> apps) async {
    final usage = await MacAppUsage.load(
      apps,
    ).timeout(const Duration(seconds: 5), onTimeout: () => const {});
    if (!mounted) return;
    _posixUsage = usage;
    final latest = _appStorageCubit.state.report;
    if (latest != null) {
      _publishPosixAppInsights(latest);
    } else if (_showsPosixAppListOnly && _appStorageCubit.state.isMeasuring) {
      // Only the app list is on screen: give it the dates.
      _publishPosixAppList();
    }
  }

  /// macOS: reveal the bundle in Finder. Linux: open the folder holding the
  /// app (or its command) in a new tab.
  Future<void> _revealInstalledApp(InstalledAppInfo app) async {
    final path =
        app.installLocation ??
        (app.executablePaths.isEmpty ? null : app.executablePaths.first);
    if (path == null || path.isEmpty) return;
    if (defaultTargetPlatform == TargetPlatform.macOS) {
      try {
        await Process.run('open', ['-R', path]);
      } on ProcessException catch (error) {
        debugPrint('Unable to reveal $path: $error');
      }
      return;
    }
    EntityOpenActions.openInNewTab(
      context,
      sourcePath: path,
      openContainingFolder: true,
    );
  }

  /// Moves a macOS app bundle to the Trash through the Cleaner queue. Its
  /// data stays and becomes leftover data. Not for macOS's own apps, CB File
  /// Hub itself or an app that is running.
  Future<void> _uninstallMacApp(AppStorageProfile profile) async {
    final l = AppLocalizations.of(context)!;
    final app = profile.app;
    final bundle = app.installLocation;
    void say(String text, {SnackBarAction? action}) => ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(text), action: action));
    if (bundle == null ||
        !bundle.endsWith('.app') ||
        !Directory(bundle).existsSync()) {
      await _revealInstalledApp(app);
      return;
    }
    if (macAppIsProtected(
      bundle,
      bundleId: app.packageFamilyName,
      ownExecutable: Platform.resolvedExecutable,
    )) {
      say(l.cleanerAppsMacUninstallProtected);
      return;
    }
    if (RunningProcesses.snapshot().runs(app)) {
      say(l.cleanerAppsMacUninstallRunning(app.displayName));
      return;
    }
    final confirmed = await CbDialog.show<bool>(
      context: context,
      dialog: CbDialog(
        title: l.cleanerAppsMacUninstallTitle(app.displayName),
        icon: PhosphorIconsLight.trash,
        destructive: true,
        showCloseButton: false,
        content: Text(l.cleanerAppsMacUninstallBody),
        actions: [
          CbButton(
            onPressed: () =>
                Navigator.of(context, rootNavigator: true).pop(false),
            label: l.cancel,
          ),
          CbButton(
            key: const ValueKey<String>('cleaner-app-mac-uninstall-confirm'),
            variant: CbButtonVariant.danger,
            onPressed: () =>
                Navigator.of(context, rootNavigator: true).pop(true),
            label: l.moveToTrash,
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final size = profile.entries
        .where((entry) => entry.kind == AppStorageKind.install)
        .fold<int>(0, (sum, entry) => sum + entry.sizeBytes);
    final result = await _cleanSelectedItems([
      JunkItem(
        path: bundle,
        sizeBytes: size,
        categoryId: 'selected_item',
        isUserSelected: true,
      ),
    ], (_, _, _) {});
    if (!mounted) return;
    if (result == null || !result.succeeded.contains(bundle)) {
      say(l.cleanerAppsMacUninstallFailed(app.displayName));
      return;
    }
    // Gone from both pages; its data shows on Leftovers after a scan.
    _appStorageCubit.dropApp(app.id);
    _posixInventory = [
      for (final listed in _posixInventory)
        if (listed.id != app.id) listed,
    ];
    // The next scan reads the installed apps again.
    _smartCleanAppsFuture = null;
    _appLeftoversGeneration++;
    _appLeftoversDiscoveryJob?.cancel();
    _appLeftoversDiscoveryJob = null;
    _appLeftoversJob?.cancel();
    _appLeftoversJob = null;
    _leftoverScanIsDeep = false;
    _leftoverScanProgress.value = null;
    _appLeftoversCubit.clear();
    say(
      l.cleanerAppsMacUninstallDone(app.displayName),
      action: SnackBarAction(
        label: l.cleanerAppsOpenLeftovers,
        onPressed: () => _setSubFeature(_CleanerSubFeature.appLeftovers),
      ),
    );
  }

  /// The Apps page's "review cleanable data" on macOS/Linux: App storage,
  /// showing only that app.
  void _reviewInAppStorage(AppStorageProfile profile) {
    _appStorageCubit.focusApp(profile.app.id);
    _setSubFeature(_CleanerSubFeature.appStorage);
  }

  void _publishAppInsightsReport(AppStorageReport report) {
    _appStorageReport = report;
    _appInsightsCubit.setReport(report);
    _publishCleanerScanContext();
  }

  void _openAppStorageFolder(AppStorageEntry entry) {
    EntityOpenActions.openInNewTab(context, sourcePath: entry.path);
  }

  /// Lists leftover folders and measures them one by one, so the page fills
  /// in while the walk runs. Independent of the full-disk scan.
  Future<void> _startLeftoverScan({bool deepScan = false}) async {
    final generation = ++_appLeftoversGeneration;
    _appLeftoversDiscoveryJob?.cancel();
    _appLeftoversDiscoveryJob = null;
    _appLeftoversJob?.cancel();
    _appLeftoversJob = null;
    final isDeepScan = Platform.isWindows && deepScan;
    _leftoverScanIsDeep = isDeepScan;
    _lastLoggedLeftoverStage = null;
    void onProgress(AppLeftoverScanProgress progress) {
      if (!mounted || generation != _appLeftoversGeneration) return;
      _logLeftoverScanStage(progress, deep: isDeepScan);
      _leftoverScanProgress.value = progress;
    }

    onProgress(
      const AppLeftoverScanProgress(stage: AppLeftoverScanStage.readingApps),
    );
    _appLeftoversCubit.setLoading();
    if (mounted) setState(() {});
    try {
      if (kCbE2E) {
        _appLeftoversCubit.setReport(
          AppLeftoverReport(
            drivePath: r'C:\',
            candidates: const <AppLeftoverCandidate>[],
            generatedAt: DateTime.now(),
          ),
        );
        return;
      }
      final environment = Map<String, String>.from(Platform.environment);
      final AppLeftoverInventory inventory;
      if (Platform.isWindows) {
        final windows = await _loadInstalledAppInventory();
        inventory = AppLeftoverInventory(
          apps: windows.apps,
          isPartial: windows.isPartial,
        );
      } else {
        inventory = await PosixAppInventoryLoader(
          environment: environment,
          operatingSystem: Platform.operatingSystem,
        ).load();
      }
      final excluded = await _ownAppPaths();
      if (!mounted || generation != _appLeftoversGeneration) return;
      const scanner = AppLeftoverScanner();
      final discoveryJob = await scanner.startDiscovery(
        inventory: inventory,
        environment: environment,
        excludedPaths: excluded,
        deepScan: isDeepScan,
        onProgress: onProgress,
      );
      if (!mounted || generation != _appLeftoversGeneration) {
        discoveryJob.cancel();
        return;
      }
      _appLeftoversDiscoveryJob = discoveryJob;
      final report = await discoveryJob.result;
      if (!mounted || generation != _appLeftoversGeneration) return;
      _appLeftoversDiscoveryJob = null;
      if (report == null) {
        _appLeftoversCubit.clear();
        return;
      }
      final paths = report.candidates.map((c) => c.path).toList();
      _appLeftoversCubit.setReport(report, scanning: paths.isNotEmpty);
      if (paths.isEmpty) return;
      final job = await scanner.measure(paths, onProgress: onProgress);
      if (!mounted || generation != _appLeftoversGeneration) {
        job.cancel();
        return;
      }
      _appLeftoversJob = job;
      // Hundreds of folders would otherwise rebuild the list once each.
      final pending = <String, AppLeftoverMeasurement>{};
      Timer? flush;
      void publish() {
        flush = null;
        if (pending.isEmpty || generation != _appLeftoversGeneration) return;
        _appLeftoversCubit.addMeasurements(Map.of(pending));
        pending.clear();
      }

      await for (final (path, measurement) in job.results) {
        if (generation != _appLeftoversGeneration) break;
        pending[path] = measurement;
        flush ??= Timer(const Duration(milliseconds: 150), publish);
      }
      flush?.cancel();
      publish();
    } catch (error) {
      if (!mounted || generation != _appLeftoversGeneration) return;
      _appLeftoversCubit.setError('$error');
    } finally {
      if (mounted && generation == _appLeftoversGeneration) {
        _appLeftoversDiscoveryJob = null;
        _appLeftoversJob = null;
        _leftoverScanProgress.value = null;
        AppLogger.info(
          '[Cleaner] Leftover ${isDeepScan ? "deep " : ""}scan finished',
        );
        _appLeftoversCubit.finishScan();
        setState(() {});
      }
    }
  }

  /// One log line per stage (and per drive in a deep scan), never per folder.
  void _logLeftoverScanStage(
    AppLeftoverScanProgress progress, {
    required bool deep,
  }) {
    final key = '${progress.stage.name}|${progress.root}';
    if (key == _lastLoggedLeftoverStage) return;
    _lastLoggedLeftoverStage = key;
    final kind = deep ? 'deep scan' : 'scan';
    final where = switch (progress.stage) {
      AppLeftoverScanStage.readingApps => 'reading installed apps',
      AppLeftoverScanStage.listingFolders =>
        'listing app data folders (first: ${progress.path})',
      AppLeftoverScanStage.checkingCandidates =>
        'checking ${progress.total} candidate folder(s) for programs',
      AppLeftoverScanStage.checkingPath =>
        'checking PATH folders for command-line tools',
      AppLeftoverScanStage.searchingDrive =>
        'searching ${progress.root} for portable apps '
            '(${progress.done}/${progress.total} drives done)',
      AppLeftoverScanStage.measuring =>
        'measuring ${progress.total} leftover folder(s)',
    };
    AppLogger.info('[Cleaner] Leftover $kind: $where');
  }

  /// Stops discovery or measuring; folders already measured stay listed.
  void _cancelLeftoverScan() {
    _appLeftoversGeneration++;
    _leftoverScanProgress.value = null;
    _appLeftoversDiscoveryJob?.cancel();
    _appLeftoversDiscoveryJob = null;
    _appLeftoversJob?.cancel();
    _appLeftoversJob = null;
    if (_appLeftoversCubit.state.status == CleanerAppLeftoversStatus.loading) {
      _leftoverScanIsDeep = false;
      _leftoverScanProgress.value = null;
      _appLeftoversCubit.clear();
    } else {
      _appLeftoversCubit.finishScan();
    }
    setState(() {});
  }

  /// This app's own folders are never leftovers, even in a dev build that is
  /// not in the uninstall list.
  Future<List<String>> _ownAppPaths() async {
    final paths = <String>[p.dirname(Platform.resolvedExecutable)];
    try {
      paths.add((await getApplicationSupportDirectory()).path);
    } catch (_) {
      // Unsupported platform or plugin missing in tests.
    }
    return paths;
  }

  void _openLeftoverFolder(String path) {
    EntityOpenActions.openInNewTab(context, sourcePath: path);
  }

  Future<void> _uninstallApp(AppStorageProfile profile) async {
    if (_isScanningAppInsights) _cancelAppInsightsScan();
    if (!AppUninstallService.supports(profile.app)) {
      await _manageInstalledApp(profile.app);
      return;
    }
    final excludedPaths = await _ownAppPaths();
    if (!mounted) return;
    final uninstallService = AppUninstallService(
      loadInventory: _loadInstalledAppInventory,
    );
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => CleanerAppUninstallDialog(
        profile: profile,
        service: uninstallService,
        excludedPaths: excludedPaths,
        onOpenFolder: _openLeftoverFolder,
        onClean: (items, onProgress) => _enqueueCleanup(items, (batch) async {
          // A previous cleanup may have held this batch in the queue.
          final fresh = await uninstallService.scan(
            profile,
            excludedPaths: excludedPaths,
          );
          if (!mounted) return null;
          if (!batch.every((item) => fresh.folders.containsKey(item.path))) {
            throw AppUninstallException(
              AppLocalizations.of(context)!.cleanerUninstallFilesChanged,
            );
          }
          return _runSelectedCleanup(
            batch,
            onProgress,
            autoSkipFailures: false,
          );
        }),
        onUninstalled: () {
          final report = _appStorageReport;
          if (!mounted || report == null) return;
          _appInsightsSharedWithAgent = false;
          _smartCleanAppsFuture = null;
          _appLeftoversGeneration++;
          _appLeftoversDiscoveryJob?.cancel();
          _appLeftoversDiscoveryJob = null;
          _appLeftoversJob?.cancel();
          _appLeftoversJob = null;
          _leftoverScanIsDeep = false;
          _leftoverScanProgress.value = null;
          _publishAppInsightsReport(
            AppStorageReport(
              drivePath: report.drivePath,
              generatedAt: DateTime.now(),
              apps: report.apps
                  .where((item) => item.app.id != profile.app.id)
                  .toList(),
              sharedOrUnattributed: report.sharedOrUnattributed,
              warnings: report.warnings,
              isPartial: report.isPartial,
            ),
          );
          _appLeftoversCubit.clear();
        },
      ),
    );
  }

  Future<void> _manageInstalledApp(InstalledAppInfo app) async {
    final packageFamilyName = app.packageFamilyName?.trim();
    final appUri =
        app.source == InstalledAppSource.msix &&
            packageFamilyName != null &&
            packageFamilyName.isNotEmpty
        ? Uri.parse(
            'ms-settings:appsfeatures-app?PFN='
            '${Uri.encodeQueryComponent(packageFamilyName)}',
          )
        : Uri.parse('ms-settings:appsfeatures');
    try {
      if (await launchUrl(appUri, mode: LaunchMode.externalApplication)) {
        return;
      }
      if (appUri.toString() != 'ms-settings:appsfeatures') {
        await launchUrl(
          Uri.parse('ms-settings:appsfeatures'),
          mode: LaunchMode.externalApplication,
        );
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('${app.displayName}: $error')));
    }
  }

  void _askAgentAboutApp(AppStorageProfile profile) {
    _appInsightsCubit.selectApp(profile.app.id);
    _askAiAboutApps();
  }

  void _reviewAppCleanableData(AppStorageProfile profile) {
    final appScanResult = _appInsightsScanResult;
    final root = appScanResult?.root;
    if (root == null) return;

    final candidates = _appStorageAnalyzer.buildCleanableReviewItems(
      profile,
      environment: _appInsightsEnvironment,
    );
    final safeItems = <JunkItem>[];
    final safeNodes = <DiskTreeNode>[];
    final acceptedPaths = <String>[];
    for (final candidate in candidates) {
      final node = _findTreeNodeByExactPath(root, candidate.path);
      if (node == null ||
          node.isSystemProtected ||
          !node.isJunk ||
          node.junkCategoryId != candidate.categoryId) {
        continue;
      }
      final normalizedPath = CleanerPaths.key(candidate.path);
      if (acceptedPaths.any(
        (parent) =>
            AppStorageAnalyzer.isSameOrDescendant(normalizedPath, parent),
      )) {
        continue;
      }
      acceptedPaths.add(normalizedPath);
      safeNodes.add(node);
      safeItems.add(
        JunkItem(
          path: candidate.path,
          sizeBytes: node.sizeBytes,
          fileCount: node.fileCount,
          categoryId: candidate.categoryId,
          isContainerOnly: candidate.isContainerOnly,
          isUserSelected: false,
        ),
      );
    }

    if (safeItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context)!.cleanerAppsNoStorageDetails,
          ),
        ),
      );
      return;
    }

    void clearSelection(DiskTreeNode node) {
      node.isSelectedForDeletion = false;
      for (final child in node.children) {
        clearSelection(child);
      }
    }

    clearSelection(root);
    _selectedTreeTargets.clear();
    _selectedTreePaths.clear();
    for (final node in safeNodes) {
      node.isSelectedForDeletion = true;
      _selectedTreeTargets.add(node);
      _selectedTreePaths.add(node.fullPath);
    }
    root.invalidateSelectionCache();
    _setSubFeature(_CleanerSubFeature.diskCleaner);
    setState(() {
      _phase = _Phase.results;
      _rootNode = root;
      _lastDiskScanResult = appScanResult;
      _selectedNode = safeNodes.first;
      _chartNode = safeNodes.first;
      _selectionAnchorPath = safeNodes.first.fullPath;
      _flatRowsValid = false;
    });
    _rebuildReviewVisibleTreePaths();
    _publishTreeSelection();
    _enterReviewMode(exactCleanableItems: safeItems);
  }

  DiskTreeNode? _findTreeNodeByExactPath(DiskTreeNode root, String path) {
    final target = CleanerPaths.key(path);
    final stack = <DiskTreeNode>[root];
    while (stack.isNotEmpty) {
      final node = stack.removeLast();
      if (CleanerPaths.key(node.fullPath) == target) {
        return node;
      }
      stack.addAll(node.children);
    }
    return null;
  }

  void _openAiPanel() {
    if (_activeSubFeature == _CleanerSubFeature.appInsights) {
      _askAiAboutApps();
      return;
    }
    _sendToAi(_buildAiSummary());
  }

  void _askAiToSelectRecommendations() {
    _sendToAi(
      AppLocalizations.of(context)!.diskCleanerAiSelectRecommendationsRequest,
      reviewEntireCleanerScan: true,
    );
  }

  /// Every group goes to the model, largest first. Long on a local model, so
  /// the toolbar shows progress and offers Stop; running it again resumes.
  void _askAiFullReview() {
    _agentFullReviewRunning = true;
    _agentReviewPercent.value = 0;
    _sendToAi(
      AppLocalizations.of(context)!.diskCleanerFullAiReviewRequest,
      reviewEntireCleanerScan: true,
      reviewAllGroups: true,
    );
  }

  void _stopAgentReview() {
    final tabId = _agentReviewStateTabId;
    final controller = AiPanelScope.maybeOf(context);
    if (tabId == null || controller == null) return;
    controller
        .blocForTab(
          tabId,
          thinkingPhrases: const ['Analyzing...', 'Checking...'],
          waitingApproval: 'Waiting for approval...',
          runningToolTemplate: 'Running {}...',
        )
        .add(const StopGeneration());
  }

  void _askAiAboutApps() {
    final report = _appStorageReport;
    if (report == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.cleanerAppsUnavailable),
        ),
      );
      return;
    }

    _appInsightsSharedWithAgent = true;
    _publishCleanerScanContext();
    final selectedAppId = _appInsightsCubit.state.selectedAppId;
    final message = StringBuffer()
      ..writeln(
        'Please call get_current_app_storage to review the App Insights '
        'report I explicitly shared from CB Agent Cleaner.',
      )
      ..writeln(
        'Summarize large apps, apps not seen recently, and safely reviewable '
        'cache. Treat missing last-opened evidence as unknown.',
      );
    if (selectedAppId != null) {
      message.writeln('The currently selected app id is $selectedAppId.');
    }
    _sendToAi(message.toString());
  }

  void _askAiAboutNode(DiskTreeNode node) {
    final l10n = AppLocalizations.of(context)!;
    final msg = StringBuffer();
    msg.writeln(l10n.diskCleanerAiDeleteAnalysisIntro);
    msg.writeln('${l10n.diskCleanerAiLabelPath}: ${node.fullPath}');
    msg.writeln(
      '${l10n.diskCleanerAiLabelType}: '
      '${node.isFile ? l10n.diskCleanerAiTypeFile : l10n.diskCleanerAiTypeFolder}',
    );
    msg.writeln('${l10n.diskCleanerAiLabelName}: ${node.name}');
    msg.writeln('${l10n.diskCleanerAiLabelSize}: ${_fmt(node.sizeBytes)}');
    msg.writeln('${l10n.diskCleanerAiLabelFiles}: ${node.fileCount}');
    if (node.isJunk) {
      msg.writeln(
        l10n.diskCleanerAiCategoryMarkedJunk(node.junkCategoryId ?? 'unknown'),
      );
    } else {
      msg.writeln(l10n.diskCleanerAiNotMarkedAsJunk);
    }
    msg.writeln();
    msg.writeln(l10n.diskCleanerAiDeleteAnalysisQuestion);
    if (_canSelectAgentTargets) {
      msg.writeln(l10n.diskCleanerAiInspectItemRequest);
    }
    _sendToAi(msg.toString());
  }

  /// Smart Clean's Temp group, handed to the agent's temp analysis. Names
  /// the largest items so the answer is about what the user sees.
  void _askAiAboutTemp(CleanerSmartCleanGroup group) {
    const maxListed = 10;
    final l10n = AppLocalizations.of(context)!;
    final msg = StringBuffer()
      ..writeln(
        l10n.cleanerSmartCleanAgentTempIntro(
          group.items.length,
          _fmt(group.bytes),
          CleanerQuickClean.tempMinAge.inDays,
        ),
      )
      ..writeln(l10n.cleanerSmartCleanAgentTempLargest);
    for (final item in group.items.take(maxListed)) {
      msg.writeln('- ${item.path} (${_fmt(item.sizeBytes)})');
    }
    if (group.items.length > maxListed) {
      msg.writeln('- …');
    }
    msg
      ..writeln()
      ..writeln(l10n.cleanerSmartCleanAgentTempRequest);
    _sendToAi(msg.toString());
  }

  void _askAiReviewPending() {
    // Ensure service has the pending items before agent calls the tool
    _service.pendingCleanupItems = _pendingCleanItems;
    _service.pendingCleanupBytes = _pendingCleanBytes;
    _sendToAi(
      'I have ${_pendingCleanItems.length} items (${_fmt(_pendingCleanBytes)}) '
      'selected for cleanup. Please call get_pending_cleanup_review to see the '
      'full list and tell me if anything looks risky.',
    );
  }

  void _sendToAi(
    String message, {
    bool reviewEntireCleanerScan = false,
    bool reviewAllGroups = false,
  }) {
    final controller = AiPanelScope.maybeOf(context);
    if (controller == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context)!.diskCleanerAiPanelUnavailable,
          ),
        ),
      );
      return;
    }
    // Get active tab ID from TabManagerBloc
    final tabState = context.read<TabManagerBloc>().state;
    final tabId = tabState.activeTabId;
    if (tabId == null) return;

    _publishCleanerScanContext();
    // Scan reviews show progress and results in Cleaner itself.
    if (!reviewEntireCleanerScan) {
      controller.open(path: '#cb-agent-cleaner', tabId: tabId);
    }
    final bloc = controller.blocForTab(
      tabId,
      initialPath: '#cb-agent-cleaner',
      thinkingPhrases: const ['Analyzing...', 'Checking...'],
      waitingApproval: 'Waiting for approval...',
      runningToolTemplate: 'Running {}...',
    );
    if (reviewEntireCleanerScan) {
      _watchAgentReviewState(tabId, restart: true);
    }
    bloc.add(
      SendMessage(
        message,
        reviewEntireCleanerScan: reviewEntireCleanerScan,
        cleanerReviewAllGroups: reviewAllGroups,
        startNewConversation: reviewEntireCleanerScan,
        cleanerReviewLanguageCode: Localizations.localeOf(context).languageCode,
      ),
    );
  }

  String _buildAiSummary() {
    final root = _rootNode;
    if (root == null) return 'Please scan my disk for junk files.';
    final buffer = StringBuffer();
    buffer.writeln(
      'Please inspect the current CB Agent Cleaner scan. Call get_current_cleaner_scan first and explain what is actually filling the drive: investigate the hotspots and known causes with explore_cleaner_scan and search_cleaner_scan. Then look up the app and system folders you are not sure about with web_search before judging them.',
    );
    // Saved results cannot be annotated on screen.
    if (_canSelectAgentTargets) {
      buffer.writeln(
        'Assess items directly on the scan screen using inspect_cleaner_scan_item and set_cleaner_scan_item_analysis.',
      );
    }
    buffer.writeln();
    buffer.writeln('I scanned drive ${root.fullPath}:');
    buffer.writeln('Total: ${_fmt(root.sizeBytes)}, ${root.fileCount} files');
    buffer.writeln('Junk found: ${_fmt(root.junkBytes)}');
    buffer.writeln('Top directories:');
    for (final child in root.children.take(8)) {
      final junkTag = child.isJunk || child.hasJunkChildren
          ? ' [JUNK: ${_fmt(child.junkBytes)}]'
          : '';
      buffer.writeln('  ${child.name}: ${_fmt(child.sizeBytes)}$junkTag');
    }
    buffer.writeln('Which junk should I clean? Any recommendations?');
    return buffer.toString();
  }

  bool _isNodeCleanable(DiskTreeNode node) {
    return node.isJunk || node.hasJunkChildren;
  }

  bool _passesTreeFilter(DiskTreeNode node) {
    if (_reviewMode) {
      return _reviewVisibleTreePaths.contains(CleanerPaths.key(node.fullPath));
    }
    if (_showGrowthOnly) return _isGrowthNodeOrAncestor(node);
    if (_showCleanableOnly) return _isNodeCleanable(node);
    if (_activePreset != _TreePreset.none) return _matchesPresetSubtree(node);
    return true;
  }

  /// True when [node] itself matches the active preset, ignoring descendants.
  bool _matchesPresetDirectly(DiskTreeNode node) {
    switch (_activePreset) {
      case _TreePreset.none:
        return true;
      case _TreePreset.largeFiles:
        return node.isFile && node.sizeBytes >= _largeFileThresholdBytes;
      case _TreePreset.logsAndCaches:
        return _logAndCacheCategoryIds.contains(node.junkCategoryId);
      case _TreePreset.installers:
        if (!node.isFile) return false;
        if (node.sizeBytes < _installerThresholdBytes) return false;
        final extension = p.extension(node.name).toLowerCase();
        return _installerExtensions.contains(extension);
    }
  }

  /// A node stays visible when it matches, or when anything beneath it does —
  /// otherwise the matching files would be unreachable in the tree.
  ///
  /// Results are memoised per (root, preset); [_invalidatePresetCache] clears
  /// the cache whenever either changes.
  bool _matchesPresetSubtree(DiskTreeNode node) {
    if (node.children.isEmpty) return _matchesPresetDirectly(node);
    final cached = _presetMatchCache[node];
    if (cached != null) return cached;
    var matches = _matchesPresetDirectly(node);
    if (!matches) {
      for (final child in node.children) {
        if (_matchesPresetSubtree(child)) {
          matches = true;
          break;
        }
      }
    }
    _presetMatchCache[node] = matches;
    return matches;
  }

  void _invalidatePresetCache() => _presetMatchCache.clear();

  void _setTreePreset(_TreePreset preset) {
    if (preset == _activePreset) return;
    setState(() {
      _activePreset = preset;
      if (preset != _TreePreset.none) {
        _showCleanableOnly = false;
        _showGrowthOnly = false;
      }
      _invalidatePresetCache();
      final root = _rootNode;
      if (preset != _TreePreset.none && root != null) {
        _expandPresetAncestors(root, 0);
      }
      _flatRowsValid = false;
    });
  }

  /// Opens the branches leading to matches so the user sees results without
  /// drilling down manually. Bounded in depth to keep very deep trees usable.
  void _expandPresetAncestors(DiskTreeNode node, int depth) {
    if (depth >= 6) return;
    if (!_matchesPresetSubtree(node)) return;
    for (final child in node.children) {
      if (child.isFile || !_matchesPresetSubtree(child)) continue;
      node.isExpanded = true;
      _expandPresetAncestors(child, depth + 1);
    }
  }

  String _presetLabel(AppLocalizations l, _TreePreset preset) {
    switch (preset) {
      case _TreePreset.none:
        return l.diskCleanerPresetAll;
      case _TreePreset.largeFiles:
        return l.diskCleanerPresetLargeFiles;
      case _TreePreset.logsAndCaches:
        return l.diskCleanerPresetLogsCaches;
      case _TreePreset.installers:
        return l.diskCleanerPresetInstallers;
    }
  }

  CleanerFolderGrowth? _growthForNode(DiskTreeNode node) {
    if (_growthByPath.isEmpty || node.isFile) return null;
    return _growthByPath[CleanerPaths.key(node.fullPath)];
  }

  bool _isGrowthNodeOrAncestor(DiskTreeNode node) {
    if (node.isFile || _growthVisiblePaths.isEmpty) return false;
    return _growthVisiblePaths.contains(CleanerPaths.key(node.fullPath));
  }

  void _expandGrowthAncestors(DiskTreeNode node) {
    if (!_isGrowthNodeOrAncestor(node)) return;
    for (final child in node.children) {
      if (child.isFile || !_isGrowthNodeOrAncestor(child)) continue;
      node.isExpanded = true;
      _expandGrowthAncestors(child);
    }
  }

  void _setGrowthOnly(bool enabled) {
    if (enabled && _recentFolderGrowth.isEmpty) return;
    setState(() {
      _showGrowthOnly = enabled;
      if (enabled) {
        _showCleanableOnly = false;
        final root = _rootNode;
        if (root != null) _expandGrowthAncestors(root);
      }
      _flatRowsValid = false;
    });
  }

  int _countCleanableNodes(DiskTreeNode? node) {
    return DiskTreeSelection.countCleanableNodes(node);
  }

  void _ensureCleanerAggregates(DiskTreeNode root) {
    if (identical(_aggregateCacheRoot, root)) return;
    _aggregateCacheRoot = root;
    _cachedJunkBytes = root.junkBytes;
    _cachedCleanableCount = _countCleanableNodes(root);
  }

  void _setAllCleanableChecked(DiskTreeNode? node, bool checked) {
    if (node == null) return;
    _agentCheckedTargets.clear();
    final selectedPaths = DiskTreeSelection.setAllCleanableChecked(
      node,
      checked,
    );
    _selectedTreePaths
      ..clear()
      ..addAll(selectedPaths);
    _selectedTreeTargets
      ..clear()
      ..addAll(DiskTreeSelection.collectDeletionTargets(node));
    _rebuildReviewVisibleTreePaths();
    _flatRowsValid = false;
    _publishTreeSelection();
    setState(() {});
  }

  /// Row label for [node]. Roll-up rows carry no real name, so they are named
  /// by how many entries the scan folded into them.
  static String _displayName(AppLocalizations l, DiskTreeNode node) {
    if (!node.isAggregate) return node.name;
    return l.diskCleanerRolledUpItems(node.aggregatedItemCount);
  }

  /// Captures only the visible expansion frontier. Expansion below a collapsed
  /// node is intentionally dropped so scan completion never walks hidden
  /// cached subtrees; [_applyExpandedPaths] still forces the selected drive
  /// root open.
  Set<String> _collectExpandedPaths(DiskTreeNode? node) {
    final paths = <String>{};
    void walk(DiskTreeNode n) {
      if (!n.isExpanded) return;
      if (n.fullPath.isNotEmpty) {
        paths.add(CleanerPaths.key(n.fullPath));
      }
      for (final child in n.children) {
        walk(child);
      }
    }

    if (node != null) walk(node);
    return paths;
  }

  void _applyExpandedPaths(DiskTreeNode node, Set<String> paths) {
    final expandedPaths = paths
        .where((path) => path.isNotEmpty)
        .map(CleanerPaths.key)
        .toSet();
    final pathsWithAncestors = <String>{};

    void addPathAndAncestors(String path) {
      pathsWithAncestors.addAll(CleanerPaths.ancestors(path));
    }

    for (final path in expandedPaths) {
      addPathAndAncestors(path);
    }

    final selectedDrive = _selectedDrive;
    final selectedDriveRoot = selectedDrive == null
        ? null
        : CleanerPaths.key(selectedDrive);

    void apply(DiskTreeNode current) {
      final currentPath = current.fullPath.isEmpty
          ? ''
          : CleanerPaths.key(current.fullPath);
      final shouldExpand =
          expandedPaths.contains(currentPath) ||
          (selectedDriveRoot != null && currentPath == selectedDriveRoot);
      current.isExpanded = shouldExpand;

      // Only inspect branches that can contain a restored expansion or that
      // carry stale expansion state from an incremental worker result. Nodes
      // outside those branches are already collapsed by construction and do
      // not need a full-tree recursive walk.
      for (final child in current.children) {
        final childPath = child.fullPath.isEmpty
            ? ''
            : CleanerPaths.key(child.fullPath);
        if (pathsWithAncestors.contains(childPath) || child.isExpanded) {
          apply(child);
        } else {
          // Clear direct stale state without descending into an unrelated
          // subtree. Descendants with explicit expansion paths are reached via
          // pathsWithAncestors even when an ancestor itself is collapsed.
          child.isExpanded = false;
        }
      }
    }

    apply(node);
  }

  /// Drop pending-clean state and return to the results tree without re-scanning.
  void _continueToResults() {
    setState(() {
      _cleanedItems = [];
      _cleanedSkippedInUseCount = 0;
      _cleanedSkippedByUserCount = 0;
      _cleanedFailureCount = 0;
      _reviewMode = false;
      _phase = _rootNode != null ? _Phase.results : _Phase.setup;
    });
    if (_rootNode == null) _startScan();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l = AppLocalizations.of(context)!;
    return Scaffold(
      body: ValueListenableBuilder<_CleanerSubFeature>(
        valueListenable: _subFeatureListenable,
        builder: (context, feature, child) {
          final destinations = <CleanerUtilityDestination>[
            if (_hasSmartClean)
              CleanerUtilityDestination(
                id: _CleanerSubFeature.smartClean.name,
                title: l.cleanerSmartCleanTitle,
                description: l.cleanerSmartCleanUtilityDescription,
                group: l.cleanerUtilitiesStorageGroup,
                icon: PhosphorIconsLight.sparkle,
              ),
            if (_hasDiskTools)
              CleanerUtilityDestination(
                id: _CleanerSubFeature.diskCleaner.name,
                title: l.cleanerDiskUsageTitle,
                description: l.cleanerDiskUtilityDescription,
                group: l.cleanerUtilitiesStorageGroup,
                icon: PhosphorIconsLight.hardDrive,
              ),
            if (_hasAppInsights)
              CleanerUtilityDestination(
                id: _CleanerSubFeature.appInsights.name,
                title: l.cleanerAppsTitle,
                description: l.cleanerAppsUtilityDescription,
                group: l.cleanerUtilitiesStorageGroup,
                icon: PhosphorIconsLight.appWindow,
              ),
            CleanerUtilityDestination(
              id: _CleanerSubFeature.appLeftovers.name,
              title: l.cleanerLeftoversTitle,
              description: l.cleanerLeftoversUtilityDescription,
              group: l.cleanerUtilitiesStorageGroup,
              icon: PhosphorIconsLight.folderDashed,
            ),
            CleanerUtilityDestination(
              id: _CleanerSubFeature.appStorage.name,
              title: l.cleanerAppStorageTitle,
              description: l.cleanerAppStorageUtilityDescription,
              group: l.cleanerUtilitiesStorageGroup,
              icon: PhosphorIconsLight.chartPieSlice,
            ),
            CleanerUtilityDestination(
              id: _CleanerSubFeature.memory.name,
              title: l.cleanerMemoryTitle,
              description: l.cleanerMemoryDescription,
              group: l.cleanerMemoryGroup,
              icon: PhosphorIconsLight.memory,
            ),
          ];
          return CleanerUtilitiesShell(
            title: l.cleanerUtilitiesTitle,
            subtitle: l.cleanerUtilitiesSubtitle,
            selectedId: feature.name,
            destinations: destinations,
            navigationEnabled: !_reviewMode,
            onSelected: (id) {
              final selected = _CleanerSubFeature.values.firstWhere(
                (candidate) => candidate.name == id,
                orElse: () => feature,
              );
              _setSubFeature(selected);
            },
            child: IndexedStack(
              index: switch (feature) {
                _CleanerSubFeature.diskCleaner => 0,
                _CleanerSubFeature.appInsights => 1,
                _CleanerSubFeature.appLeftovers => 2,
                _CleanerSubFeature.smartClean => 3,
                _CleanerSubFeature.appStorage => 4,
                _CleanerSubFeature.memory => 5,
              },
              children: [
                RepaintBoundary(
                  key: const ValueKey<String>('cleaner-storage-results-pane'),
                  child: _hasDiskTools
                      ? AnimatedSwitcher(
                          duration: const Duration(milliseconds: 300),
                          child: _buildPhase(theme, l),
                        )
                      : const SizedBox.shrink(),
                ),
                RepaintBoundary(
                  key: const ValueKey<String>('cleaner-apps-results-pane'),
                  child: _hasAppInsights
                      ? _buildAppsFeature(theme, l)
                      : const SizedBox.shrink(),
                ),
                RepaintBoundary(
                  key: const ValueKey<String>('cleaner-leftovers-pane'),
                  child: _buildLeftoversFeature(),
                ),
                RepaintBoundary(
                  key: const ValueKey<String>('cleaner-smart-clean-pane'),
                  child: _hasSmartClean
                      ? _buildSmartCleanFeature(l)
                      : const SizedBox.shrink(),
                ),
                RepaintBoundary(
                  key: const ValueKey<String>('cleaner-app-storage-pane'),
                  child: _buildAppStorageFeature(),
                ),
                RepaintBoundary(
                  key: const ValueKey<String>('cleaner-memory-pane'),
                  child: Focus(
                    focusNode: _memoryFocusNode,
                    child: CleanerMemoryView(
                      cubit: _memoryCubit,
                      showAppIcons: Platform.isWindows || Platform.isMacOS,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildPhase(ThemeData theme, AppLocalizations l) {
    switch (_phase) {
      case _Phase.setup:
        return _buildSetup(theme, l);
      case _Phase.results:
      case _Phase.cleaned:
        // Keep the tree and dashboard mounted while showing the cleanup result.
        // Returning to them reuses their layout, filters and cached insights.
        final cleaned = _phase == _Phase.cleaned;
        if (cleaned && _rootNode == null) return _buildCleaned(theme, l);
        return IndexedStack(
          key: const ValueKey('cleaner-results-and-cleaned'),
          index: cleaned ? 1 : 0,
          children: [
            ExcludeFocus(
              excluding: cleaned,
              child: TickerMode(
                enabled: !cleaned,
                child: _buildResults(theme, l),
              ),
            ),
            if (cleaned) _buildCleaned(theme, l),
          ],
        );
    }
  }

  // ---------------------------------------------------------------------------
  // Setup phase — drive picker + animated scan button
  // ---------------------------------------------------------------------------

  Widget _buildSetup(ThemeData theme, AppLocalizations l) {
    // Scroll when the drive grid + last-scan card exceed the pane height
    // (common with many volumes or a short window).
    return LayoutBuilder(
      key: const ValueKey('setup'),
      builder: (context, constraints) {
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight - 32),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    l.diskCleanerScanTitle,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    l.diskCleanerSelectDrives,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 20),
                  // Drive picker — capacity bars make the drive that needs
                  // attention obvious without reading any numbers.
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      alignment: WrapAlignment.center,
                      children: _drives
                          .map((d) => _buildDriveCard(theme, l, d))
                          .toList(growable: false),
                    ),
                  ),
                  const SizedBox(height: 24),
                  _buildScanButton(l),
                  const SizedBox(height: 24),
                  _buildLastScanCard(theme, l),
                  const SizedBox(height: 18),
                  if (_aiAvailable)
                    _buildAcrylicChip(
                      theme: theme,
                      icon: PhosphorIconsLight.sparkle,
                      label: l.diskCleanerAskAgent,
                      onTap: _openAiPanel,
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// Selectable drive tile showing a used/total capacity bar. The bar turns
  /// amber past 85% and red past 95% so space pressure reads at a glance.
  Widget _buildDriveCard(ThemeData theme, AppLocalizations l, DriveSpace d) {
    final selected = _selectedDrive == d.path;
    final fraction = _driveUsedFraction(d);
    final isCritical = fraction >= 0.95;
    final isLow = fraction >= 0.85;
    final barColor = isCritical
        ? theme.colorScheme.error
        : (isLow ? Colors.orange : theme.colorScheme.primary);
    final label = d.label.isNotEmpty ? '${d.path} (${d.label})' : d.path;

    return SizedBox(
      width: 250,
      child: CbSurface(
        onPressed: () => setState(() => _selectedDrive = d.path),
        selected: selected,
        radius: 12,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(
                  PhosphorIconsLight.hardDrive,
                  size: 16,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (isLow) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: barColor.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      l.diskCleanerDriveLowSpace,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: barColor,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: fraction,
                minHeight: 6,
                backgroundColor: theme.colorScheme.onSurface.withValues(
                  alpha: 0.10,
                ),
                valueColor: AlwaysStoppedAnimation<Color>(barColor),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l.diskCleanerDriveCapacity(
                _fmt(d.usedBytes),
                _fmt(d.totalBytes),
                _fmt(d.freeBytes),
              ),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  /// Shortcut to Smart Clean, plus what the previous scan of the selected
  /// drive found when there is one. Most users only want that — the tree and
  /// pie chart are the advanced path. Smart Clean needs no prior scan, so the
  /// card shows on first use too.
  Widget _buildLastScanCard(ThemeData theme, AppLocalizations l) {
    final summary = _lastScanFor(_selectedDrive);

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 520),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: CbDecorations.card(context, radius: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (summary != null) ...[
              Row(
                children: [
                  Icon(
                    PhosphorIconsLight.clockCounterClockwise,
                    size: 16,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l.diskCleanerLastScanFound(
                        _relativeTimeLabel(l, summary.scannedAt),
                        _fmt(summary.junkBytes),
                      ),
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],
            Row(
              children: [
                Expanded(
                  child: Text(
                    l.diskCleanerQuickCleanHint,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton.tonalIcon(
                  key: const ValueKey<String>('cleaner-open-smart-clean'),
                  style: FilledButton.styleFrom(shape: _cleanerButtonShape),
                  onPressed: _openSmartClean,
                  icon: const Icon(PhosphorIconsLight.sparkle, size: 16),
                  label: Text(l.cleanerSmartCleanTitle),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Human-friendly "3 days ago" style label for the previous scan time.
  String _relativeTimeLabel(AppLocalizations l, DateTime when) {
    final delta = DateTime.now().difference(when);
    if (delta.inMinutes < 5) return l.diskCleanerTimeJustNow;
    if (delta.inHours < 24) return l.diskCleanerTimeToday;
    final days = delta.inDays;
    if (days <= 1) return l.diskCleanerTimeYesterday;
    if (days < 7) return l.diskCleanerTimeDaysAgo(days);
    final weeks = days ~/ 7;
    if (weeks < 5) return l.diskCleanerTimeWeeksAgo(weeks);
    return l.diskCleanerTimeMonthsAgo(days ~/ 30);
  }

  /// Primary call to action for the setup phase. A plain filled pill: the
  /// state that matters (a drive is picked or it isn't) is carried by the
  /// button's own enabled styling, so nothing has to animate to draw the eye.
  Widget _buildScanButton(AppLocalizations l) {
    final enabled = _selectedDrive != null && !_isScanningAppInsights;
    return FilledButton.icon(
      key: const ValueKey<String>('cleaner-scan-cta'),
      onPressed: enabled ? () => _startScan() : null,
      icon: const Icon(PhosphorIconsLight.magnifyingGlass, size: 18),
      label: Text(l.diskCleanerScanTitle),
      // The design system pins every button to a fixed height, so a taller
      // CTA has to raise that height rather than pad its way past it —
      // vertical padding alone just clips the label.
      style: FilledButton.styleFrom(
        fixedSize: const Size.fromHeight(40),
        minimumSize: const Size(0, 40),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        shape: _cleanerButtonShape,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Results phase — 2-panel: tree (left) + pie chart (right)
  // ---------------------------------------------------------------------------

  Future<void> _deleteCurrentSelectionImmediately({
    required bool permanent,
  }) async {
    final nodes = _selectedTreeNodes();
    if (nodes.isEmpty) return;

    final l = AppLocalizations.of(context)!;
    final totalBytes = nodes.fold<int>(0, (sum, node) => sum + node.sizeBytes);

    // Confirm before deleting.
    if (permanent) {
      final confirmed = await _showPermanentDeleteDialog(
        itemCount: nodes.length,
        bytes: totalBytes,
        fromRecycleBin: false,
      );
      if (confirmed != true) return;
    } else {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(_trashAction(l)),
          content: Text(
            '${nodes.length == 1 ? nodes.first.name : '${nodes.length} items'}\n${_fmt(totalBytes)}',
          ),
          actions: [
            TextButton(
              style: TextButton.styleFrom(shape: _cleanerButtonShape),
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(l.cancel),
            ),
            FilledButton(
              autofocus: true,
              style: FilledButton.styleFrom(shape: _cleanerButtonShape),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(_trashAction(l)),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    if (!mounted) return;

    final items = nodes
        .map(
          (node) => JunkItem(
            path: node.fullPath,
            sizeBytes: node.sizeBytes,
            fileCount: node.fileCount,
            categoryId: node.junkCategoryId ?? 'selected_item',
            isContainerOnly: false,
            isUserSelected: true,
          ),
        )
        .toList();

    setState(() {
      _pendingCleanItems = items;
      _pendingCleanBytes = totalBytes;
      _selectedCleanMode = permanent
          ? _CleanDeleteMode.permanent
          : _CleanDeleteMode.recycleBin;
      _reviewMode = false;
    });

    _service.pendingCleanupItems = items;
    _service.pendingCleanupBytes = totalBytes;

    await _cleanJunk(permanent: permanent);
  }

  List<DiskTreeNode> _selectedTreeNodes() {
    return List<DiskTreeNode>.unmodifiable(
      _selectedTreeTargets.where((node) => !node.isSystemProtected),
    );
  }

  void _publishTreeSelection() {
    _selectedTreePaths
      ..clear()
      ..addAll(_selectedTreeTargets.map((node) => node.fullPath));
    _selectedTreePathListenable.value = Set<String>.unmodifiable(
      _selectedTreePaths,
    );
    _publishCleanerScanContext();
  }

  void _rebuildReviewVisibleTreePaths() {
    _reviewVisibleTreePaths.clear();
    for (final target in _selectedTreeTargets) {
      _reviewVisibleTreePaths.addAll(CleanerPaths.ancestors(target.fullPath));
    }
  }

  void _replaceTreeTargets(Iterable<DiskTreeNode> targets) {
    final nextTargets = targets
        .where((node) => !node.isSystemProtected)
        .toSet();
    for (final current in _selectedTreeTargets) {
      if (!nextTargets.contains(current)) {
        current.isSelectedForDeletion = false;
      }
    }
    for (final target in nextTargets) {
      target.isSelectedForDeletion = true;
    }
    _selectedTreeTargets
      ..clear()
      ..addAll(nextTargets);
    _rebuildReviewVisibleTreePaths();
    _publishTreeSelection();
  }

  String? _activeTabId() {
    try {
      return context.read<TabManagerBloc>().state.activeTabId;
    } catch (_) {
      return null;
    }
  }

  void _scheduleDiskProgressContextPublication() {
    if (!mounted || _diskProgressContextTimer?.isActive == true) return;
    _diskProgressContextTimer = Timer(_diskProgressContextThrottle, () {
      _diskProgressContextTimer = null;
      if (mounted) _publishCleanerScanContext();
    });
  }

  void _cancelDiskProgressContextPublication() {
    _diskProgressContextTimer?.cancel();
    _diskProgressContextTimer = null;
  }

  void _publishCleanerScanContext() {
    if (!mounted) return;
    if (!identical(_agentAnalysisRoot, _rootNode)) {
      _agentAnalysisRoot = _rootNode;
      _agentInspectingNode = null;
      _agentReviewedItems.clear();
      _agentCheckedTargets.clear();
    }
    final tabId = widget.tabId ?? _activeTabId();
    if (tabId == null || tabId.isEmpty) return;
    _publishedCleanerContextTabId = tabId;
    final scanResult = identical(_lastDiskScanResult?.root, _rootNode)
        ? _lastDiskScanResult
        : null;
    _service.publishCleanerScanContext(
      ownerTabId: tabId,
      root: _rootNode,
      selectedPath: _selectedNode?.fullPath,
      chartPath: _chartNode?.fullPath,
      isScanning: _isScanningFullDisk || _agentScanning,
      isCached: _isShowingCachedDiskScan,
      appStorageReport: _appStorageReport,
      selectedAppId: _appInsightsCubit.state.selectedAppId,
      appInsightsSharedWithAgent: _appInsightsSharedWithAgent,
      selectTargets: _canSelectAgentTargets
          ? (nodes, replace) => _selectAgentTargets(tabId, nodes, replace)
          : null,
      reviewItem: _canSelectAgentTargets
          ? (node, analysis) => _reviewAgentItem(tabId, node, analysis)
          : null,
      reviewGroup: _canSelectAgentTargets
          ? (group, analysis) => _reviewAgentGroup(tabId, group, analysis)
          : null,
      coverageIssues: scanResult?.coverageIssues ?? const [],
      oldLargeItems: scanResult?.oldLargeItems ?? const [],
    );
  }

  bool _reviewAgentItem(
    String tabId,
    DiskTreeNode node,
    CleanerItemAnalysis? analysis,
  ) {
    if (!_canSelectAgentTargets || _activeTabId() != tabId) return false;
    _chartUpdateTimer?.cancel();
    final filtersChanged =
        _showCleanableOnly ||
        _showGrowthOnly ||
        _activePreset != _TreePreset.none;
    setState(() {
      _showCleanableOnly = false;
      _showGrowthOnly = false;
      _activePreset = _TreePreset.none;
      if (filtersChanged) {
        _invalidatePresetCache();
        _flatRowsValid = false;
      }
      _agentInspectingNode = analysis == null ? node : null;
      if (analysis != null) {
        _agentReviewedItems[node.fullPath] = CleanerReviewedItem(
          node: node,
          analysis: analysis,
        );
      }
      // For a file keep the containing directory's chart visible, so the
      // highlighted row can be understood alongside its siblings.
      _chartNode = node.isFile ? _parentOfScannedNode(node) ?? node : node;
    });
    if (analysis != null) {
      if (analysis.selectForCleanup) {
        _toggleTreeTarget(node, true);
        _agentCheckedTargets.add(node);
      } else if (_agentCheckedTargets.remove(node)) {
        _toggleTreeTarget(node, false);
      }
    }
    _revealNodeInTree(node, requestKeyboardFocus: false);
    _watchAgentReviewState(tabId);
    _publishCleanerScanContext();
    return true;
  }

  void _watchAgentReviewState(String tabId, {bool restart = false}) {
    if (_agentReviewStateTabId == tabId && !restart) return;
    final controller = AiPanelScope.maybeOf(context);
    if (controller == null) return;
    _agentReviewStateSub?.cancel();
    _agentReviewStateTabId = tabId;
    final bloc = controller.blocForTab(
      tabId,
      thinkingPhrases: const ['Analyzing...', 'Checking...'],
      waitingApproval: 'Waiting for approval...',
      runningToolTemplate: 'Running {}...',
    );
    _agentReviewStateSub = bloc.stream.listen((state) {
      if (!mounted) return;
      if (state.isLoading && _agentFullReviewRunning) {
        final review = _service.fullCleanerReview(tabId);
        if (review != null && review.total > 0) {
          _agentReviewPercent.value = review.reviewed * 100 ~/ review.total;
        }
      }
      final clearInspection = !state.isLoading && _agentInspectingNode != null;
      if (_agentReviewLoading == state.isLoading && !clearInspection) return;
      setState(() {
        _agentReviewLoading = state.isLoading;
        if (!state.isLoading) _agentFullReviewRunning = false;
        // Completion, failure and Stop all end the live inspecting indicator.
        if (clearInspection) _agentInspectingNode = null;
      });
    });
  }

  bool _reviewAgentGroup(
    String tabId,
    CleanerReviewGroup group,
    CleanerItemAnalysis analysis,
  ) {
    if (!_canSelectAgentTargets || _activeTabId() != tabId) return false;
    final previousTargets = analysis.selectForCleanup
        ? _selectedTreeTargets.toSet()
        : const <DiskTreeNode>{};
    Set<DiskTreeNode>? nextTargets;
    final review = _service.fullCleanerReview(tabId);
    final indexedGroup =
        identical(review?.root, _rootNode) && review!.ownsGroup(group);
    setState(() {
      _agentInspectingNode = null;
      // Quick review changes advice, not every member row. Use the prepared
      // index to visit only existing UI entries and agent-owned checks, even
      // when a single group contains hundreds of thousands of files.
      bool belongsToGroup(DiskTreeNode node) => indexedGroup
          ? identical(review.groupForPath(node.fullPath), group)
          : group.nodes.contains(node);
      if (group.nodes.length <=
          _agentReviewedItems.length + _agentCheckedTargets.length) {
        for (final node in group.nodes) {
          _agentReviewedItems.remove(node.fullPath);
          if (!analysis.selectForCleanup && _agentCheckedTargets.remove(node)) {
            (nextTargets ??= _selectedTreeTargets.toSet()).remove(node);
          }
        }
      } else {
        _agentReviewedItems.removeWhere((_, item) => belongsToGroup(item.node));
        if (!analysis.selectForCleanup) {
          final withdrawn = _agentCheckedTargets.where(belongsToGroup).toList();
          for (final node in withdrawn) {
            _agentCheckedTargets.remove(node);
            (nextTargets ??= _selectedTreeTargets.toSet()).remove(node);
          }
        }
      }
      _agentReviewedItems[group.representative.fullPath] = CleanerReviewedItem(
        node: group.representative,
        analysis: analysis,
        coveredItems: group.nodes.length,
      );
    });
    if (analysis.selectForCleanup) {
      // CLEAN groups contain only scanner-confirmed safe files or empty folders.
      // Never select a parent folder on the strength of its members' verdict.
      _replaceTreeTargets(
        _canonicalTreeTargets([..._selectedTreeTargets, ...group.nodes]),
      );
      _agentCheckedTargets.addAll(
        group.nodes.where(
          (node) =>
              _selectedTreeTargets.contains(node) &&
              !previousTargets.contains(node),
        ),
      );
      _rootNode?.invalidateSelectionCache();
    } else if (nextTargets != null) {
      _replaceTreeTargets(nextTargets!);
      _rootNode?.invalidateSelectionCache();
    }
    _watchAgentReviewState(tabId);
    _publishCleanerScanContext();
    return true;
  }

  DiskTreeNode? _parentOfScannedNode(DiskTreeNode target) {
    final root = _rootNode;
    if (root == null) return null;
    final review = _service.fullCleanerReview(widget.tabId ?? _activeTabId());
    if (identical(review?.root, root)) {
      final parent = review?.parentOf(target);
      if (parent != null) return parent;
    }
    final stack = <DiskTreeNode>[root];
    while (stack.isNotEmpty) {
      final node = stack.removeLast();
      if (node.children.contains(target)) return node;
      stack.addAll(node.children.where((child) => !child.isFile));
    }
    return null;
  }

  /// Why the agent review cannot start now, shown instead of a silently
  /// disabled button. Null when it can (or the toolbar is not showing).
  String? _agentReviewBlockedReason(AppLocalizations l) {
    if (_isShowingCachedDiskScan) return l.diskCleanerAiNeedsFreshScan;
    if (_isScanningFullDisk || _agentScanning || _isRefreshingNode) {
      return l.diskCleanerAiWaitForScan;
    }
    if (_isCleaningJunk || _reviewMode) return l.diskCleanerAiWaitForCleanup;
    return null;
  }

  bool get _canSelectAgentTargets =>
      mounted &&
      _phase == _Phase.results &&
      _activeSubFeature == _CleanerSubFeature.diskCleaner &&
      !_reviewMode &&
      !_isScanningFullDisk &&
      !_agentScanning &&
      !_isCleaningJunk &&
      !_isRefreshingNode &&
      !_isShowingCachedDiskScan;

  List<DiskTreeNode>? _selectAgentTargets(
    String tabId,
    List<DiskTreeNode> nodes,
    bool replace,
  ) {
    if (!_canSelectAgentTargets || _activeTabId() != tabId) return null;
    final root = _rootNode;
    if (root == null || nodes.isEmpty) return null;
    final targets = _canonicalTreeTargets([
      if (!replace) ..._selectedTreeTargets,
      ...nodes,
    ]);
    if (targets.isEmpty) return const <DiskTreeNode>[];
    _chartUpdateTimer?.cancel();
    setState(() {
      _showCleanableOnly = false;
      _showGrowthOnly = false;
      _activePreset = _TreePreset.none;
      _invalidatePresetCache();
      _flatRowsValid = false;
      _chartNode = targets.first;
    });
    _replaceTreeTargets(targets);
    root.invalidateSelectionCache();
    DiskTreeSelection.expandAncestorsOfSelection(root);
    _revealNodeInTree(targets.first);
    _publishCleanerScanContext();
    return _selectedTreeNodes();
  }

  Set<DiskTreeNode> _canonicalTreeTargets(Iterable<DiskTreeNode> nodes) {
    final paths = {
      for (final node in nodes)
        if (node.fullPath.isNotEmpty && !node.isSystemProtected)
          node: CleanerPaths.key(node.fullPath),
    };
    final sorted = paths.keys.toList()
      ..sort((a, b) => paths[a]!.length.compareTo(paths[b]!.length));
    final targets = <DiskTreeNode>{};
    final targetPaths = <String>{};
    for (final node in sorted) {
      final path = paths[node]!;
      var covered = false;
      for (final ancestor in CleanerPaths.ancestors(path)) {
        if (targetPaths.contains(ancestor)) {
          covered = true;
          break;
        }
      }
      if (covered) {
        continue;
      }
      targets.add(node);
      targetPaths.add(path);
    }
    return targets;
  }

  void _selectTreeRow(DiskTreeNode node, List<_FlatRow> visibleRows) {
    if (node.fullPath.isEmpty) return;
    _agentCheckedTargets.clear();
    _resultsFocusNode.requestFocus();
    _selectedNode = node;
    _focusedTreePathListenable.value = node.fullPath;

    final keyboard = HardwareKeyboard.instance;
    final isCtrl = keyboard.isControlPressed || keyboard.isMetaPressed;
    final isShift = keyboard.isShiftPressed;
    final appliedRange =
        isShift && _selectRangeFromAnchor(node, visibleRows, additive: isCtrl);
    if (!appliedRange && isCtrl) {
      _toggleTreeTarget(node, !_selectedTreeTargets.contains(node));
      _selectionAnchorPath = node.fullPath;
    } else if (!appliedRange) {
      _replaceTreeTargets(<DiskTreeNode>[node]);
      _selectionAnchorPath = node.fullPath;
    }
    if (_reviewMode) {
      setState(() => _flatRowsValid = false);
    }
    _scheduleChartNodeUpdate(node);
  }

  /// Selects every row between the anchor and [node], replacing the current
  /// selection unless [additive]. Returns false when either end is not shown.
  bool _selectRangeFromAnchor(
    DiskTreeNode node,
    List<_FlatRow> visibleRows, {
    required bool additive,
  }) {
    final anchorPath = _selectionAnchorPath;
    if (anchorPath == null) return false;
    final anchorIndex = visibleRows.indexWhere(
      (row) => row.node.fullPath == anchorPath,
    );
    final currentIndex = visibleRows.indexWhere(
      (row) => row.node.fullPath == node.fullPath,
    );
    if (anchorIndex < 0 || currentIndex < 0) return false;
    final range = visibleRows
        .sublist(
          math.min(anchorIndex, currentIndex),
          math.max(anchorIndex, currentIndex) + 1,
        )
        .map((row) => row.node);
    _replaceTreeTargets(
      _canonicalTreeTargets(
        additive ? <DiskTreeNode>[..._selectedTreeTargets, ...range] : range,
      ),
    );
    return true;
  }

  void _toggleTreeTarget(DiskTreeNode node, bool checked) {
    _agentCheckedTargets.remove(node);
    final targets = DiskTreeSelection.setExactTargetChecked(
      _selectedTreeTargets,
      node,
      checked,
    );
    _replaceTreeTargets(targets);
    if (_reviewMode) {
      setState(() => _flatRowsValid = false);
    }
  }

  void _scheduleChartNodeUpdate(DiskTreeNode node) {
    _chartUpdateTimer?.cancel();
    _chartUpdateTimer = Timer(const Duration(milliseconds: 120), () {
      if (!mounted || _chartNode == node) return;
      setState(() => _chartNode = node);
      _publishCleanerScanContext();
    });
  }

  KeyEventResult _handleResultsKeyEvent(FocusNode node, KeyEvent event) {
    if (_rootNode == null) return KeyEventResult.ignored;
    if (BrowserLikeKeyboardShortcuts.isTextInputFocused()) {
      return KeyEventResult.ignored;
    }

    final isKeyDown = event is KeyDownEvent || event is KeyRepeatEvent;
    if (!isKeyDown) return KeyEventResult.ignored;

    final key = event.logicalKey;
    final isCtrl =
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    final isShift = HardwareKeyboard.instance.isShiftPressed;
    // A Mac's ⌫ key is backspace; forward Delete needs fn. Use Finder's
    // ⌘⌫ (Trash) and ⌥⌘⌫ (delete immediately), plus ⇧⌫ as the Mac
    // spelling of Windows' Shift+Delete. Checked before the Ctrl/⌘
    // shortcuts below because ⌘ also counts as Ctrl there.
    final macPermanentDelete =
        DesktopShortcuts.isMacOS &&
        (DesktopShortcuts.matches(
              event,
              LogicalKeyboardKey.backspace,
              meta: true,
              alt: true,
              includeRepeats: true,
            ) ||
            DesktopShortcuts.matches(
              event,
              LogicalKeyboardKey.backspace,
              shift: true,
              includeRepeats: true,
            ));
    final macTrashDelete =
        DesktopShortcuts.isMacOS &&
        DesktopShortcuts.matches(
          event,
          LogicalKeyboardKey.backspace,
          meta: true,
          includeRepeats: true,
        );
    final isDeleteKey =
        key == LogicalKeyboardKey.delete ||
        macTrashDelete ||
        macPermanentDelete;

    if (_activeSubFeature == _CleanerSubFeature.appInsights) {
      if (isCtrl && key == LogicalKeyboardKey.keyA) {
        final visibleApps = _appInsightsCubit.state.visibleApps;
        if (visibleApps.isNotEmpty) {
          _appInsightsCubit.selectApp(visibleApps.first.app.id);
        }
        return KeyEventResult.handled;
      }
      if (isDeleteKey) {
        // App Insights never maps keyboard deletion to files, app data, or an
        // uninstaller. Cleanup must go through the confirmed cache review.
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    if (isCtrl && key == LogicalKeyboardKey.keyA) {
      _setAllCleanableChecked(_rootNode, true);
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.space) {
      final focused = _selectedNode;
      if (focused != null && focused.fullPath.isNotEmpty) {
        _toggleTreeTarget(focused, !_selectedTreeTargets.contains(focused));
      }
      return KeyEventResult.handled;
    }

    if (isDeleteKey) {
      unawaited(
        _deleteCurrentSelectionImmediately(
          permanent: macPermanentDelete || (!macTrashDelete && isShift),
        ),
      );
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.arrowDown) {
      _moveTreeFocus(1, extend: isShift, additive: isCtrl);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      _moveTreeFocus(-1, extend: isShift, additive: isCtrl);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.home) {
      _moveTreeFocusTo(0, extend: isShift, additive: isCtrl);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.end) {
      _moveTreeFocusTo(
        (_cachedFlatRows?.length ?? 1) - 1,
        step: -1,
        extend: isShift,
        additive: isCtrl,
      );
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      _expandOrDescendFocusedRow();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      _collapseOrAscendFocusedRow();
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  int _focusedRowIndex() {
    final rows = _cachedFlatRows;
    if (rows == null || rows.isEmpty) return -1;
    final focusedPath = _selectedNode?.fullPath;
    if (focusedPath == null || focusedPath.isEmpty) return -1;
    return rows.indexWhere((row) => row.node.fullPath == focusedPath);
  }

  /// Moves keyboard focus [delta] visible rows and scrolls it into view.
  void _moveTreeFocus(int delta, {bool extend = false, bool additive = false}) {
    final rows = _cachedFlatRows;
    if (rows == null || rows.isEmpty) return;
    final current = _focusedRowIndex();
    final next = current < 0
        ? (delta > 0 ? 0 : rows.length - 1)
        : (current + delta).clamp(0, rows.length - 1);
    _moveTreeFocusTo(
      next,
      step: delta.sign,
      extend: extend,
      additive: additive,
    );
  }

  /// Focuses the row at [index]. With [extend] (Shift held) it also selects
  /// from the anchor to that row, like Shift+click.
  void _moveTreeFocusTo(
    int index, {
    int step = 1,
    bool extend = false,
    bool additive = false,
  }) {
    final rows = _cachedFlatRows;
    if (rows == null || rows.isEmpty) return;
    var target = index.clamp(0, rows.length - 1);
    // Roll-up rows have no path to focus; step over them instead of stopping.
    while (rows[target].node.fullPath.isEmpty) {
      target += step;
      if (target < 0 || target >= rows.length) return;
    }
    final node = rows[target].node;
    final previousPath = _selectedNode?.fullPath;
    setState(() {
      _selectedNode = node;
      _chartNode = node;
    });
    _focusedTreePathListenable.value = node.fullPath;
    // The review list shows only selected rows, so a range there would drop
    // the rest of the selection; Shift just moves the focus.
    if (extend && !_reviewMode) {
      _agentCheckedTargets.clear();
      if (!_selectRangeFromAnchor(node, rows, additive: additive)) {
        // The anchor is gone (collapsed or filtered out): restart the range
        // from the row that had the focus.
        _selectionAnchorPath = previousPath;
        if (!_selectRangeFromAnchor(node, rows, additive: additive)) {
          _selectionAnchorPath = node.fullPath;
          _selectRangeFromAnchor(node, rows, additive: additive);
        }
      }
    } else {
      _selectionAnchorPath = node.fullPath;
    }
    _scrollTreeRowIntoView(target);
  }

  void _scrollTreeRowIntoView(int index) {
    if (!_treeScrollController.hasClients) return;
    final position = _treeScrollController.position;
    final rowTop = index * _treeRowExtent;
    final rowBottom = rowTop + _treeRowExtent;
    double? target;
    if (rowTop < position.pixels) {
      target = rowTop;
    } else if (rowBottom > position.pixels + position.viewportDimension) {
      target = rowBottom - position.viewportDimension;
    }
    if (target == null) return;
    _treeScrollController.jumpTo(
      target.clamp(position.minScrollExtent, position.maxScrollExtent),
    );
  }

  /// Right arrow: expand a collapsed folder, or step into its first child.
  void _expandOrDescendFocusedRow() {
    final node = _selectedNode;
    if (node == null || node.isFile || node.children.isEmpty) return;
    if (!node.isExpanded) {
      setState(() {
        node.isExpanded = true;
        _flatRowsValid = false;
      });
      return;
    }
    _moveTreeFocus(1);
  }

  /// Left arrow: collapse an expanded folder, or step out to its parent.
  void _collapseOrAscendFocusedRow() {
    final node = _selectedNode;
    if (node == null) return;
    if (!node.isFile && node.isExpanded && node.children.isNotEmpty) {
      setState(() {
        node.isExpanded = false;
        _flatRowsValid = false;
      });
      return;
    }
    final rows = _cachedFlatRows;
    final current = _focusedRowIndex();
    if (rows == null || current <= 0) return;
    final currentDepth = rows[current].depth;
    for (var index = current - 1; index >= 0; index--) {
      if (rows[index].depth < currentDepth) {
        _moveTreeFocusTo(index);
        return;
      }
    }
  }

  void _setSubFeature(_CleanerSubFeature feature) {
    if (_activeSubFeature == feature) return;
    _activeSubFeature = feature;
    _subFeatureListenable.value = feature;
    if (feature == _CleanerSubFeature.appLeftovers) {
      // Keeps Delete and Ctrl+A away from the hidden Disk Usage tree.
      _leftoversFocusNode.requestFocus();
    } else if (_showsAppInsightsData) {
      _appsFocusNode.requestFocus();
      if (_appInsightsCubit.state.status == CleanerAppInsightsStatus.idle) {
        if (_isScanningFullDisk) {
          _appInsightsCubit.setLoading();
        } else {
          unawaited(_startAppInsightsScan());
        }
      }
    } else if (feature == _CleanerSubFeature.diskCleaner) {
      _resultsFocusNode.requestFocus();
    } else if (feature == _CleanerSubFeature.smartClean) {
      // Keeps Delete and Ctrl+A away from the hidden Disk Usage tree.
      _smartCleanFocusNode.requestFocus();
    } else if (feature == _CleanerSubFeature.appStorage) {
      _appStorageFocusNode.requestFocus();
    } else if (feature == _CleanerSubFeature.memory) {
      _memoryFocusNode.requestFocus();
      // A snapshot goes stale quickly: read a new one on every visit.
      unawaited(_memoryCubit.refresh());
    }
    _publishCleanerScanContext();
  }

  void _selectAppInsightsDrive(String? drivePath) {
    if (drivePath == null ||
        drivePath == _appInsightsDrive ||
        _isScanningFullDisk) {
      return;
    }
    if (_isScanningAppInsights) {
      _appInsightsGeneration++;
    }
    _appInsightsSharedWithAgent = false;
    _appInsightsProgressListenable.value = null;
    _appInsightsCubit.clear();
    setState(() {
      _appInsightsDrive = drivePath;
      _appStorageReport = null;
      _appInsightsScanResult = null;
      _isScanningAppInsights = false;
    });
    _publishCleanerScanContext();
    unawaited(_startAppInsightsScan());
  }

  String _driveDisplayName(DriveSpace drive) {
    return drive.label.trim().isEmpty
        ? drive.path
        : '${drive.path}  ${drive.label}';
  }

  /// Drive picker and rescan for the panes fed by the shared App Insights
  /// scan. [keyPrefix] keeps each pane's widget keys distinct.
  Widget _buildAppInsightsHeader(
    ThemeData theme,
    AppLocalizations l, {
    required IconData icon,
    required String title,
    required String keyPrefix,
  }) {
    final selectedDrivePath =
        _appInsightsDrive ?? _defaultDrivePath(_drives) ?? r'C:\';
    DriveSpace? selectedDrive;
    for (final drive in _drives) {
      if (drive.path == selectedDrivePath) {
        selectedDrive = drive;
        break;
      }
    }
    final canChangeDrive = !_isScanningFullDisk;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Icon(icon, size: 19, color: theme.colorScheme.primary),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                // macOS and Linux: the title says enough.
                if (!_usesPosixAppInsights)
                  ValueListenableBuilder<FullDiskScanProgress?>(
                    valueListenable: _appInsightsProgressListenable,
                    builder: (context, progress, child) {
                      final text = progress == null
                          ? selectedDrive == null
                                ? selectedDrivePath
                                : l.diskCleanerDriveFree(
                                    _driveDisplayName(selectedDrive),
                                    _fmt(selectedDrive.freeBytes),
                                  )
                          : l.diskCleanerScannedProgress(
                              _fmt(progress.bytesScanned),
                              progress.filesScanned,
                            );
                      return Text(
                        text,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          // macOS and Linux measure per-user app folders, not a drive.
          if (!_usesPosixAppInsights) ...[
            CbSelect<String>(
              key: ValueKey<String>('$keyPrefix-drive-picker'),
              width: 190,
              size: CbSelectSize.lg,
              value: selectedDrive?.path,
              placeholder: l.diskCleanerSelectDrives,
              enabled: canChangeDrive,
              onChanged: _selectAppInsightsDrive,
              items: [
                for (final drive in _drives)
                  CbSelectItem<String>(
                    value: drive.path,
                    // The menu has room for the free space, the 190px
                    // trigger does not.
                    label: l.diskCleanerDriveFree(
                      _driveDisplayName(drive),
                      _fmt(drive.freeBytes),
                    ),
                    triggerLabel: _driveDisplayName(drive),
                  ),
              ],
            ),
            const SizedBox(width: 8),
          ],
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(shape: _cleanerButtonShape),
            key: ValueKey<String>('$keyPrefix-rescan'),
            onPressed: _isScanningFullDisk
                ? null
                : _isScanningAppInsights
                ? _cancelAppInsightsScan
                : () => unawaited(_startAppInsightsScan(refresh: true)),
            icon: _isScanningAppInsights
                ? const Icon(Icons.stop_rounded, size: 16)
                : const Icon(
                    PhosphorIconsLight.arrowCounterClockwise,
                    size: 16,
                  ),
            label: Text(
              _isScanningAppInsights
                  ? l.diskCleanerCancel
                  : l.diskCleanerScanAgain,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAppsFeature(ThemeData theme, AppLocalizations l) {
    return Focus(
      focusNode: _appsFocusNode,
      onKeyEvent: _handleResultsKeyEvent,
      child: Column(
        key: const ValueKey<String>('cleaner-apps-feature'),
        children: [
          _buildAppInsightsHeader(
            theme,
            l,
            icon: PhosphorIconsLight.appWindow,
            title: l.cleanerAppsTitle,
            keyPrefix: 'cleaner-apps',
          ),
          const Divider(height: 1),
          if (_isScanningAppInsights) _buildAppsScanStrip(l),
          Expanded(
            child: _usesPosixAppInsights
                ? CleanerAppsView(
                    cubit: _appInsightsCubit,
                    onOpenFolder: _openAppStorageFolder,
                    onManageApp: (app) => unawaited(_revealInstalledApp(app)),
                    manageLabel: defaultTargetPlatform == TargetPlatform.macOS
                        ? l.cleanerAppsShowInFinder
                        : l.openContainingFolder,
                    // Linux apps come from package managers that need root.
                    onUninstallApp:
                        defaultTargetPlatform == TargetPlatform.macOS &&
                            !_isCleaningJunk &&
                            !_isScanningAppInsights
                        ? (profile) => unawaited(_uninstallMacApp(profile))
                        : null,
                    onReviewCleanable: _reviewInAppStorage,
                    onAskAgent: _askAgentAboutApp,
                    scanHint: l.cleanerAppsPosixScanHint,
                  )
                : CleanerAppsView(
                    cubit: _appInsightsCubit,
                    onOpenFolder: _openAppStorageFolder,
                    onManageApp: _manageInstalledApp,
                    onUninstallApp: _isCleaningJunk ? null : _uninstallApp,
                    onReviewCleanable: _isScanningAppInsights
                        ? null
                        : _reviewAppCleanableData,
                    onAskAgent: _askAgentAboutApp,
                  ),
          ),
        ],
      ),
    );
  }

  /// Apps still loading above the list already shown (before that, the
  /// list's own centered panel says so). macOS and Linux show the App
  /// storage scan's count.
  Widget _buildAppsScanStrip(AppLocalizations l) {
    return BlocBuilder<CleanerAppInsightsCubit, CleanerAppInsightsState>(
      bloc: _appInsightsCubit,
      buildWhen: (previous, current) => previous.status != current.status,
      builder: (context, apps) {
        if (apps.status != CleanerAppInsightsStatus.ready) {
          return const SizedBox.shrink();
        }
        final strip = _usesPosixAppInsights
            ? BlocBuilder<CleanerAppStorageCubit, CleanerAppStorageState>(
                bloc: _appStorageCubit,
                builder: (context, storage) => CleanerScanStrip(
                  title: l.cleanerAppStorageMeasuringApps,
                  trailing: '${storage.done}/${storage.total}',
                  value: storage.total == 0
                      ? null
                      : storage.done / storage.total,
                ),
              )
            : CleanerScanStrip(title: l.cleanerAppsLoading);
        return Padding(
          key: const ValueKey<String>('cleaner-apps-scan-strip'),
          padding: const EdgeInsets.fromLTRB(
            CbSpacing.lg,
            CbSpacing.md,
            CbSpacing.lg,
            0,
          ),
          child: strip,
        );
      },
    );
  }

  /// Smart Clean scans the safest junk categories, plus the Recycle Bin on
  /// Windows as an unchecked, clearly permanent extra.
  static List<String> get _smartCleanCategoryIds => <String>[
    ...CleanerQuickClean.categoryIds(),
    for (final category in CleanerCategories.all())
      if (category.reviewOnly) category.id,
    if (Platform.isWindows) 'recycle_bin',
  ];

  Widget _buildSmartCleanFeature(AppLocalizations l) {
    return Focus(
      focusNode: _smartCleanFocusNode,
      child: CleanerSmartCleanView(
        cubit: _smartCleanCubit,
        categoryIds: _smartCleanCategoryIds,
        categoryTitle: (id) => _junkCategoryTitle(l, id),
        categoryReason: (id) => _junkReason(l, id),
        usesTrash: !Platform.isWindows,
        onOpenReviewFile: (path) => EntityOpenActions.openInNewTab(
          context,
          sourcePath: path,
          openContainingFolder: !Directory(path).existsSync(),
        ),
        // The temp analysis reads Windows-only evidence.
        onAskAgent: Platform.isWindows ? _askAiAboutTemp : null,
      ),
    );
  }

  Widget _buildAppStorageFeature() {
    return Focus(
      focusNode: _appStorageFocusNode,
      child: CleanerAppStorageView(
        cubit: _appStorageCubit,
        usesTrash: !Platform.isWindows,
        showAppIcons: Platform.isWindows || Platform.isMacOS,
        onOpenFolder: _openLeftoverFolder,
        onOpenLeftovers: () => _setSubFeature(_CleanerSubFeature.appLeftovers),
        // Apps keep some caches open; skip those instead of asking about
        // each one, like Smart Clean.
        onClean: (items, onProgress) =>
            _cleanSelectedItems(items, onProgress, autoSkipFailures: true),
      ),
    );
  }

  /// Shortcut from the Disk usage start screen.
  void _openSmartClean() {
    _setSubFeature(_CleanerSubFeature.smartClean);
    final status = _smartCleanCubit.state.status;
    if (status == CleanerSmartCleanStatus.idle ||
        status == CleanerSmartCleanStatus.failure) {
      unawaited(_smartCleanCubit.scan());
    }
  }

  Widget _buildLeftoversFeature() {
    return Focus(
      focusNode: _leftoversFocusNode,
      child: CleanerLeftoversView(
        cubit: _appLeftoversCubit,
        usesTrash: !Platform.isWindows,
        supportsDeepScan: Platform.isWindows,
        deepScan: _leftoverScanIsDeep,
        scanProgress: _leftoverScanProgress,
        onScan: _isCleaningJunk ? null : () => unawaited(_startLeftoverScan()),
        onDeepScan: _isCleaningJunk || !Platform.isWindows
            ? null
            : () => unawaited(_startLeftoverScan(deepScan: true)),
        onCancel: _cancelLeftoverScan,
        onOpenFolder: _openLeftoverFolder,
        onClean: _cleanSelectedItems,
      ),
    );
  }

  Widget _buildResults(ThemeData theme, AppLocalizations l) {
    final root = _rootNode!;
    final viewNode = _chartNode ?? _selectedNode ?? root;
    final review = _service.fullCleanerReview(widget.tabId ?? _activeTabId());
    final showOverview =
        identical(review?.root, root) &&
        review!.isComplete &&
        review.groups.isNotEmpty &&
        !_isShowingCachedDiskScan &&
        !_isScanningFullDisk;
    return Focus(
      focusNode: _resultsFocusNode,
      autofocus: _phase == _Phase.results,
      onKeyEvent: _handleResultsKeyEvent,
      child: Column(
        key: const ValueKey('results'),
        children: [
          // Top toolbar
          _buildResultsToolbar(theme, l, root),
          const Divider(height: 1),
          if (!_isScanningFullDisk && _lastDiskScanResult != null)
            CleanerDashboard(
              root: root,
              oldLargeItems: _lastDiskScanResult!.oldLargeItems,
              formatBytes: _fmt,
              formatDate: _formatInsightDate,
              onReveal: (path) {
                final node = findNearestDisplayedTreeNodeForPath(root, path);
                if (node != null) _revealNodeInTree(node);
              },
              onOpen: (path, isFile) => EntityOpenActions.openInNewTab(
                context,
                sourcePath: path,
                preferredTabName: isFile
                    ? p.basename(p.dirname(path))
                    : p.basename(path),
                openContainingFolder: isFile,
              ),
            ),
          const Divider(height: 1),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) => Column(
                children: [
                  if (showOverview) ...[
                    SizedBox(
                      height: math.min(310.0, constraints.maxHeight * 0.48),
                      child: CleanerReviewOverview(
                        review: review,
                        coverageIssueCount:
                            _lastDiskScanResult?.coverageIssues.length ?? 0,
                        onReveal: (node) => _revealNodeInTree(node),
                      ),
                    ),
                    const Divider(height: 1),
                  ],
                  Expanded(
                    child: Row(
                      children: [
                        // Left: tree view (~65%)
                        Expanded(
                          flex: 65,
                          child: _buildTreePanel(theme, l, root),
                        ),
                        const VerticalDivider(width: 1),
                        // Right: pie chart (~35%). Old-large evidence is full-width
                        // above this split so folder rows remain easy to discover.
                        Expanded(
                          flex: 35,
                          child: Column(
                            children: [
                              if (_agentInspectingNode != null ||
                                  _agentReviewedItems.isNotEmpty) ...[
                                Expanded(
                                  flex: 45,
                                  child: CleanerAgentAnalysisPanel(
                                    key: const ValueKey(
                                      'cleaner-agent-analysis-panel',
                                    ),
                                    inspectingNode: _agentInspectingNode,
                                    showSummary: false,
                                    focusedPath: _selectedNode?.fullPath,
                                    items: _agentReviewedItems.values.toList(),
                                    review: _service.fullCleanerReview(
                                      widget.tabId ?? _activeTabId(),
                                    ),
                                    onReveal: (node) => _revealNodeInTree(node),
                                  ),
                                ),
                                const Divider(height: 1),
                              ],
                              Expanded(
                                flex: 55,
                                child: _buildPiePanel(theme, l, viewNode),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          ValueListenableBuilder<Set<String>>(
            valueListenable: _selectedTreePathListenable,
            builder: (context, _, _) => _buildBottomBar(theme, l),
          ),
        ],
      ),
    );
  }

  Widget _buildResultsToolbar(
    ThemeData theme,
    AppLocalizations l,
    DiskTreeNode root,
  ) {
    _ensureCleanerAggregates(root);
    final junkBytes = _cachedJunkBytes;
    final cleanableCount = _cachedCleanableCount;
    final hasStatus =
        _isScanningFullDisk ||
        _agentScanning ||
        _isShowingCachedDiskScan ||
        _lastDiskScanResult?.scanMode == FullDiskScanMode.incremental ||
        _lastDiskScanResult?.incrementalFallbackReason != null;

    Widget buildDriveInfo() {
      final driveSummary = l.diskCleanerDriveSummary(
        root.fullPath,
        _fmt(root.sizeBytes),
        root.fileCount,
      );
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            PhosphorIconsLight.hardDrive,
            size: 18,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              driveSummary,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      );
    }

    Widget buildStatus() {
      if (_isScanningFullDisk) {
        final progress = _diskProgressListenable.value;
        final currentPath = progress?.currentPath ?? '';
        return Text(
          progress?.isIncremental == true
              ? (currentPath.isEmpty
                    ? l.diskCleanerIncrementalScanTitle
                    : '${l.diskCleanerIncrementalScanTitle} • $currentPath')
              : (progress == null ? l.diskCleanerScanRunning : currentPath),
          key: const ValueKey<String>('cleaner-full-scan-status'),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        );
      }

      if (_agentScanning) {
        return Row(
          children: [
            AppWaveLoader(size: 22, color: theme.colorScheme.tertiary),
            const SizedBox(width: 6),
            Icon(
              PhosphorIconsLight.sparkle,
              size: 14,
              color: theme.colorScheme.tertiary,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                _agentCurrentPath.isEmpty
                    ? (_agentStatus.isEmpty
                          ? l.diskCleanerScanRunning
                          : _agentStatus)
                    : l.diskCleanerAgentPath(_agentCurrentPath),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.tertiary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (_agentItemsFound > 0) ...[
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  l.diskCleanerItemsBytes(
                    _agentItemsFound,
                    _fmt(_agentBytesFound),
                  ),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ],
        );
      }

      if (_isShowingCachedDiskScan) {
        return Text(
          l.diskCleanerCachedResultStatus,
          key: const ValueKey<String>('cleaner-cached-result-status'),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        );
      }

      final result = _lastDiskScanResult;
      if (result?.scanMode == FullDiskScanMode.incremental) {
        return Text(
          l.diskCleanerIncrementalScanProgress(result!.changedDirectoryCount),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        );
      }
      if (result?.incrementalFallbackReason != null) {
        return Text(
          l.diskCleanerFullScanFallback,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        );
      }

      return const SizedBox.shrink();
    }

    Widget boundedAction(Widget child, {double maxWidth = 220}) {
      return ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      );
    }

    final junkBadge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        l.diskCleanerJunkSummary(_fmt(junkBytes)),
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: Colors.orange.shade700,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );

    // What the tree shows: presets and filters, grouped on the left.
    final filters = <Widget>[
      // Preset views — "how do I get space back" shortcuts that don't
      // require walking the hierarchy.
      boundedAction(
        PopupMenuButton<_TreePreset>(
          popUpAnimationStyle: CbPopoverTransition.menuStyleOf(context),
          key: const ValueKey<String>('cleaner-preset-menu'),
          tooltip: l.diskCleanerPresetTooltip,
          initialValue: _activePreset,
          onSelected: _setTreePreset,
          itemBuilder: (_) => _TreePreset.values
              .map(
                (preset) => PopupMenuItem<_TreePreset>(
                  value: preset,
                  child: Text(_presetLabel(l, preset)),
                ),
              )
              .toList(growable: false),
          child: Chip(
            avatar: const Icon(PhosphorIconsLight.funnel, size: 16),
            label: Text(
              _presetLabel(l, _activePreset),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            backgroundColor: _activePreset == _TreePreset.none
                ? null
                : theme.colorScheme.primaryContainer,
          ),
        ),
      ),
      boundedAction(
        CbTooltip(
          message: l.diskCleanerShowCleanableOnly,
          child: FilterChip(
            label: Text(
              l.diskCleanerCleanableOnlyChip(cleanableCount),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            selected: _showCleanableOnly,
            onSelected: (v) => setState(() {
              _showCleanableOnly = v;
              if (v) _showGrowthOnly = false;
              _flatRowsValid = false;
            }),
          ),
        ),
      ),
      if (_recentFolderGrowth.isNotEmpty)
        boundedAction(
          CbTooltip(
            message: l.diskCleanerGrowthTitle,
            child: FilterChip(
              key: const ValueKey<String>('cleaner-growth-filter'),
              avatar: const Icon(PhosphorIconsLight.trendUp, size: 16),
              label: Text(
                l.diskCleanerGrowthFilter(_recentFolderGrowth.length),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              selected: _showGrowthOnly,
              onSelected: _setGrowthOnly,
            ),
          ),
        ),
    ];

    // What to do with it: one menu per concern, the scan last.
    final actions = <Widget>[
      _buildCheckMenu(l),
      if (_aiAvailable) ...[
        // Asking only reads the scan, so saved results allow it too. The
        // agent ignores new messages while it is reviewing.
        boundedAction(
          OutlinedButton.icon(
            key: const ValueKey<String>('cleaner-ask-agent'),
            style: OutlinedButton.styleFrom(shape: _cleanerButtonShape),
            onPressed: _agentReviewLoading ? null : _openAiPanel,
            icon: const Icon(PhosphorIconsLight.chatCircleDots, size: 16),
            label: Text(
              l.diskCleanerAskAgent,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        _buildAgentReviewButton(theme, l),
      ],
      boundedAction(
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(shape: _cleanerButtonShape),
          onPressed: () {
            if (_isScanningFullDisk) {
              _service.cancelFullDiskScan();
              _diskScanGeneration++;
              _cancelDiskProgressContextPublication();
              _diskProgressListenable.value = null;
              _isScanningFullDisk = false;
              setState(() {});
              return;
            }
            unawaited(_startScan(forceRefresh: true));
          },
          icon: Icon(
            _isScanningFullDisk
                ? Icons.stop_rounded
                : PhosphorIconsLight.arrowCounterClockwise,
            size: 16,
          ),
          label: Text(
            _isScanningFullDisk ? l.diskCleanerCancel : l.diskCleanerScanAgain,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
      if (!_isScanningFullDisk)
        CbTooltip(
          message: l.diskCleanerSelectDrives,
          child: IconButton.outlined(
            key: const ValueKey<String>('cleaner-select-drives'),
            style: IconButton.styleFrom(shape: _cleanerButtonShape),
            onPressed: _returnToDriveSetup,
            icon: const Icon(PhosphorIconsLight.hardDrives, size: 18),
          ),
        ),
    ];

    Widget status() => ValueListenableBuilder<FullDiskScanProgress?>(
      valueListenable: _diskProgressListenable,
      builder: (context, _, _) => buildStatus(),
    );

    Widget actionRow() => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (index, action) in actions.indexed) ...[
          if (index > 0) const SizedBox(width: 8),
          action,
        ],
      ],
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Row 1: the drive and its junk on the left, actions on the right.
          // Row 2: tree filters on the left, scan status on the right.
          if (constraints.maxWidth >= 1040) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(child: buildDriveInfo()),
                          const SizedBox(width: 10),
                          Flexible(child: junkBadge),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    actionRow(),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Wrap(spacing: 8, runSpacing: 6, children: filters),
                    ),
                    if (hasStatus) ...[
                      const SizedBox(width: 16),
                      Expanded(
                        flex: 2,
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: status(),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Flexible(child: buildDriveInfo()),
                  const SizedBox(width: 10),
                  Flexible(child: junkBadge),
                ],
              ),
              if (hasStatus) ...[const SizedBox(height: 6), status()],
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [...filters, ...actions],
              ),
            ],
          );
        },
      ),
    );
  }

  /// Check / uncheck every cleanable row: one menu instead of two buttons.
  Widget _buildCheckMenu(AppLocalizations l) => MenuAnchor(
    menuChildren: [
      MenuItemButton(
        key: const ValueKey<String>('cleaner-check-all'),
        leadingIcon: const Icon(PhosphorIconsLight.checkSquare, size: 16),
        onPressed: () => _setAllCleanableChecked(_rootNode, true),
        child: Text(l.diskCleanerCheckAllCleanable),
      ),
      MenuItemButton(
        key: const ValueKey<String>('cleaner-uncheck-all'),
        leadingIcon: const Icon(PhosphorIconsLight.square, size: 16),
        onPressed: () => _setAllCleanableChecked(_rootNode, false),
        child: Text(l.diskCleanerUncheckAll),
      ),
    ],
    builder: (context, controller, _) => OutlinedButton.icon(
      key: const ValueKey<String>('cleaner-check-menu'),
      style: OutlinedButton.styleFrom(shape: _cleanerButtonShape),
      onPressed: () =>
          controller.isOpen ? controller.close() : controller.open(),
      icon: const Icon(PhosphorIconsLight.checkSquare, size: 16),
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(l.diskCleanerSelectionMenu),
          const SizedBox(width: 4),
          const Icon(PhosphorIconsLight.caretDown, size: 12),
        ],
      ),
    ),
  );

  /// A split button: the main half starts the quick overview, the caret
  /// offers the full AI review, and Stop while either runs.
  Widget _buildAgentReviewButton(ThemeData theme, AppLocalizations l) {
    final busy = _agentReviewLoading;
    final canStart = _canSelectAgentTargets && !busy;
    final blockedReason = busy ? null : _agentReviewBlockedReason(l);
    const radius = Radius.circular(CbRadii.button);
    const gap = Radius.circular(3);
    // Two-line rows: the app's compact menu theme sizes items for one line.
    final twoLineItem = MenuItemButton.styleFrom(
      minimumSize: const Size(0, 72),
      maximumSize: const Size(double.infinity, 96),
      visualDensity: VisualDensity.standard,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    );
    Widget menuEntry(String title, String hint) => ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 320),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
          Text(
            hint,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CbTooltip(
          message:
              blockedReason ??
              (_agentFullReviewRunning
                  ? l.diskCleanerFullAiReviewHint
                  : l.diskCleanerQuickReviewHint),
          child: FilledButton.tonalIcon(
            key: const ValueKey<String>('cleaner-agent-select-recommendations'),
            style: FilledButton.styleFrom(
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.horizontal(left: radius, right: gap),
              ),
            ),
            onPressed: canStart ? _askAiToSelectRecommendations : null,
            icon: busy
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CbLoadingText(compact: true),
                  )
                : const Icon(PhosphorIconsLight.sparkle, size: 16),
            label: busy && _agentFullReviewRunning
                ? ValueListenableBuilder<int>(
                    valueListenable: _agentReviewPercent,
                    builder: (context, percent, _) =>
                        Text(l.diskCleanerAiReviewProgress(percent)),
                  )
                : Text(
                    l.diskCleanerSuggestAndSelect,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
          ),
        ),
        const SizedBox(width: 2),
        MenuAnchor(
          alignmentOffset: const Offset(0, 4),
          menuChildren: busy
              ? [
                  MenuItemButton(
                    key: const ValueKey<String>('cleaner-agent-stop-review'),
                    leadingIcon: const Icon(Icons.stop_rounded, size: 18),
                    onPressed: _stopAgentReview,
                    child: Text(l.diskCleanerStopAiReview),
                  ),
                ]
              : [
                  if (blockedReason != null) ...[
                    // Say why the entries below are unavailable.
                    Padding(
                      key: const ValueKey<String>('cleaner-agent-blocked'),
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 320),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              PhosphorIconsLight.info,
                              size: 16,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                blockedReason,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (_isShowingCachedDiskScan)
                      MenuItemButton(
                        key: const ValueKey<String>('cleaner-agent-rescan'),
                        leadingIcon: const Icon(
                          PhosphorIconsLight.arrowCounterClockwise,
                          size: 18,
                        ),
                        onPressed: () =>
                            unawaited(_startScan(forceRefresh: true)),
                        child: Text(l.diskCleanerScanAgain),
                      ),
                    const Divider(height: 1),
                  ],
                  MenuItemButton(
                    style: twoLineItem,
                    leadingIcon: const Icon(
                      PhosphorIconsLight.sparkle,
                      size: 18,
                    ),
                    onPressed: canStart ? _askAiToSelectRecommendations : null,
                    child: menuEntry(
                      l.diskCleanerSuggestAndSelect,
                      l.diskCleanerQuickReviewHint,
                    ),
                  ),
                  MenuItemButton(
                    key: const ValueKey<String>('cleaner-agent-full-review'),
                    style: twoLineItem,
                    leadingIcon: const Icon(
                      PhosphorIconsLight.listChecks,
                      size: 18,
                    ),
                    onPressed: canStart ? _askAiFullReview : null,
                    child: menuEntry(
                      l.diskCleanerFullAiReview,
                      l.diskCleanerFullAiReviewHint,
                    ),
                  ),
                ],
          builder: (context, controller, _) => CbTooltip(
            message: l.diskCleanerAiReviewOptions,
            child: FilledButton.tonal(
              key: const ValueKey<String>('cleaner-agent-review-menu'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(36, 40),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.horizontal(
                    left: gap,
                    right: radius,
                  ),
                ),
              ),
              onPressed: () =>
                  controller.isOpen ? controller.close() : controller.open(),
              child: const Icon(PhosphorIconsLight.caretDown, size: 14),
            ),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Tree panel (left)
  // ---------------------------------------------------------------------------

  // Cached flattened rows for the tree view
  List<_FlatRow>? _cachedFlatRows;
  DiskTreeNode? _cachedFlatRoot;
  bool _flatRowsValid = false;

  Widget _buildTreePanel(
    ThemeData theme,
    AppLocalizations l,
    DiskTreeNode root,
  ) {
    // Re-flatten only when cache is invalid or the root object changed.
    if (!_flatRowsValid || _cachedFlatRows == null || _cachedFlatRoot != root) {
      // Tree mutations reset [_cachedFlatRoot] (or swap the root), which is
      // what stales preset matches. Expand/collapse, selection and filter
      // toggles only re-flatten, so they keep the memoised matches instead
      // of re-walking the whole disk tree on every click.
      if (_cachedFlatRoot != root) _invalidatePresetCache();
      final rows = <_FlatRow>[];
      void flatten(
        DiskTreeNode node,
        int depth,
        int parentSize,
        _FlatRow? parent,
      ) {
        if (!_passesTreeFilter(node)) return;
        final row = _FlatRow(
          node: node,
          depth: depth,
          parentSize: parentSize,
          parent: parent,
        );
        rows.add(row);
        if (node.isExpanded && !node.isFile) {
          for (final child in node.children) {
            flatten(child, depth + 1, node.sizeBytes, row);
          }
        }
      }

      for (final child in root.children) {
        flatten(child, 0, root.sizeBytes, null);
      }
      _cachedFlatRows = rows;
      _cachedFlatRoot = root;
      _flatRowsValid = true;
    }

    final flatRows = _cachedFlatRows!;

    return Column(
      children: [
        // Column headers
        Container(
          color: theme.colorScheme.surfaceContainerHighest.withValues(
            alpha: 0.4,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              const SizedBox(width: 20), // expand arrow space
              Expanded(
                flex: 4,
                child: Text(
                  l.diskCleanerColumnName,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              SizedBox(
                width: 80,
                child: Text(
                  l.diskCleanerColumnSize,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                  textAlign: TextAlign.right,
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 90,
                child: Text(
                  l.diskCleanerColumnPercentOfParent,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              SizedBox(
                width: 60,
                child: Text(
                  l.diskCleanerColumnFiles,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                  textAlign: TextAlign.right,
                ),
              ),
            ],
          ),
        ),
        // Tree rows — flat ListView.builder for smooth scrolling
        Expanded(
          child: root.children.isEmpty
              ? ValueListenableBuilder<FullDiskScanProgress?>(
                  valueListenable: _diskProgressListenable,
                  builder: (context, progress, child) => CleanerScanPanel(
                    title: _isScanningFullDisk
                        ? l.diskCleanerBuildingTree
                        : l.diskCleanerNoFilesFound,
                    detail: progress == null
                        ? null
                        : l.diskCleanerSizeFiles(
                            _fmt(progress.bytesScanned),
                            progress.filesScanned,
                          ),
                    detailKey: const ValueKey<String>(
                      'cleaner-full-scan-tree-progress',
                    ),
                  ),
                )
              : ListView.builder(
                  controller: _treeScrollController,
                  itemCount: flatRows.length,
                  itemExtent: _treeRowExtent,
                  itemBuilder: (context, index) {
                    final row = flatRows[index];
                    return _FlatTreeRowWidget(
                      row: row,
                      theme: theme,
                      growth: _growthForNode(row.node),
                      selectedPaths: _selectedTreePathListenable,
                      focusedPath: _focusedTreePathListenable,
                      agentAnalysis:
                          _agentReviewedItems[row.node.fullPath]?.analysis ??
                          _service
                              .fullCleanerReview(widget.tabId ?? _activeTabId())
                              ?.analysisForPath(row.node.fullPath),
                      agentInspecting: identical(
                        _agentInspectingNode,
                        row.node,
                      ),
                      onTap: () => _selectTreeRow(row.node, flatRows),
                      onExpandToggle: row.node.isFile
                          ? null
                          : () => setState(() {
                              row.node.isExpanded = !row.node.isExpanded;
                              _flatRowsValid = false;
                            }),
                      onAskAi: _aiAvailable
                          ? () => _askAiAboutNode(row.node)
                          : null,
                      onShowContextMenu: _showNodeContextMenu,
                    );
                  },
                ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Pie chart panel (right)
  // ---------------------------------------------------------------------------

  /// Index of the pie slice matching the currently focused tree node, so the
  /// chart and the tree visibly agree on what is selected.
  int? _pieHighlightIndex(List<DiskTreeNode> topChildren) {
    final focused = _selectedNode;
    if (focused == null) return null;
    for (var i = 0; i < topChildren.length; i++) {
      if (identical(topChildren[i], focused)) return i;
    }
    return null;
  }

  /// Maps a tap inside the pie to a slice index, mirroring the geometry in
  /// [_PieChartPainter]. Returns null for taps outside the circle or in the
  /// gap left by children beyond the top 10.
  int? _pieSegmentAt(
    Offset position,
    Size size,
    List<_PieSegment> segments,
    double total,
  ) {
    if (total <= 0) return null;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 8;
    final delta = position - center;
    if (delta.distance > radius) return null;

    // The painter starts drawing at -pi/2 (12 o'clock) and sweeps clockwise.
    var angle = math.atan2(delta.dy, delta.dx) + math.pi / 2;
    if (angle < 0) angle += 2 * math.pi;

    var start = 0.0;
    for (var i = 0; i < segments.length; i++) {
      final sweep = segments[i].value / total * 2 * math.pi;
      if (angle >= start && angle < start + sweep) return i;
      start += sweep;
    }
    return null;
  }

  /// Focuses [target] in the tree: expands every ancestor, selects the row,
  /// and scrolls it into view. Used by the pie slices and the legend so the
  /// chart acts as a navigator instead of a read-only picture.
  ///
  /// The chart itself deliberately stays on the current parent — re-rooting it
  /// would make the slice the user just clicked disappear from under the
  /// cursor.
  void _revealNodeInTree(
    DiskTreeNode target, {
    bool requestKeyboardFocus = true,
  }) {
    final root = _rootNode;
    if (root == null || target.fullPath.isEmpty) return;

    final targetUpper = CleanerPaths.key(target.fullPath);
    var structureChanged = false;
    bool expandTowards(DiskTreeNode node) {
      if (identical(node, target)) return true;
      for (final child in node.children) {
        final childUpper = CleanerPaths.key(child.fullPath);
        // Prune branches that cannot contain the target.
        if (!identical(child, target) &&
            targetUpper != childUpper &&
            !CleanerPaths.contains(childUpper, targetUpper)) {
          continue;
        }
        if (expandTowards(child)) {
          structureChanged = structureChanged || !node.isExpanded;
          node.isExpanded = true;
          return true;
        }
      }
      return false;
    }

    final review = _service.fullCleanerReview(widget.tabId ?? _activeTabId());
    final ancestors = identical(review?.root, root)
        ? review?.ancestorsOf(target)
        : null;
    if (ancestors != null) {
      for (final ancestor in ancestors) {
        structureChanged = structureChanged || !ancestor.isExpanded;
        ancestor.isExpanded = true;
      }
    } else {
      expandTowards(root);
    }

    setState(() {
      _selectedNode = target;
      if (structureChanged) _flatRowsValid = false;
    });
    _focusedTreePathListenable.value = target.fullPath;
    _selectionAnchorPath = target.fullPath;
    if (requestKeyboardFocus) _resultsFocusNode.requestFocus();

    // The flat rows are rebuilt during the next build, so the row index is
    // only known after this frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final index = _focusedRowIndex();
      if (index >= 0) _scrollTreeRowIntoView(index);
    });
  }

  /// The dates of one entry in the pie panel, on one line when they fit. A
  /// folder also shows its newest file, because its own date misses changes
  /// deeper inside it.
  Widget _nodeDates(
    AppLocalizations l,
    DiskTreeNode node,
    TextStyle? style, {
    WrapAlignment alignment = WrapAlignment.start,
  }) {
    // Roll-up rows stand for many files and have no path or date of their own.
    if (node.fullPath.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 12,
      alignment: alignment,
      children: [
        CleanerModifiedDate(
          node: node,
          formatDate: _formatInsightDate,
          style: style,
        ),
        if (!node.isFile)
          if (node.newestFileModified case final newest?)
            Text(
              l.cleanerNewestFileInside(_formatInsightDate(newest)),
              style: style,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
      ],
    );
  }

  Widget _buildPiePanel(
    ThemeData theme,
    AppLocalizations l,
    DiskTreeNode node,
  ) {
    if (_isScanningFullDisk) {
      return ValueListenableBuilder<FullDiskScanProgress?>(
        valueListenable: _diskProgressListenable,
        builder: (context, progress, child) => CleanerScanPanel(
          title: l.diskCleanerAnalyzingDisk,
          detail: progress == null
              ? l.diskCleanerPieChartPending
              : l.diskCleanerScannedProgress(
                  _fmt(progress.bytesScanned),
                  progress.filesScanned,
                ),
          detailKey: const ValueKey<String>('cleaner-full-scan-pie-progress'),
          path: progress?.currentPath,
        ),
      );
    }

    final children = node.children.where((c) => c.sizeBytes > 0).toList();
    if (children.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              PhosphorIconsLight.chartPie,
              size: 44,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(
              _isScanningFullDisk
                  ? l.diskCleanerPieChartPendingScan
                  : l.diskCleanerPieEmpty,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    final topChildren = children.take(10).toList(growable: false);
    final segments = <_PieSegment>[];
    for (var i = 0; i < topChildren.length; i++) {
      final child = topChildren[i];
      segments.add(
        _PieSegment(
          value: child.sizeBytes.toDouble(),
          color: child.isJunk || child.hasJunkChildren
              ? Colors.orange
              : _pieColor(i),
          label: _displayName(l, child),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Text(
            node.name,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            _fmt(node.sizeBytes),
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: theme.colorScheme.primary,
            ),
          ),
          _nodeDates(
            l,
            node,
            theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            alignment: WrapAlignment.center,
          ),
          const SizedBox(height: 16),
          // Pie chart — clicking a slice reveals that folder in the tree.
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final size = Size(constraints.maxWidth, constraints.maxHeight);
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (details) {
                    final index = _pieSegmentAt(
                      details.localPosition,
                      size,
                      segments,
                      node.sizeBytes.toDouble(),
                    );
                    if (index != null) {
                      _revealNodeInTree(topChildren[index]);
                    }
                  },
                  child: CustomPaint(
                    size: Size.infinite,
                    painter: _PieChartPainter(
                      segments: segments,
                      total: node.sizeBytes.toDouble(),
                      highlightIndex: _pieHighlightIndex(topChildren),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          // Legend
          Expanded(
            child: ListView(
              children: topChildren.asMap().entries.map((entry) {
                final idx = entry.key;
                final c = entry.value;
                final color = c.isJunk || c.hasJunkChildren
                    ? Colors.orange
                    : _pieColor(idx);
                final pct = node.sizeBytes > 0
                    ? (c.sizeBytes / node.sizeBytes * 100).toStringAsFixed(1)
                    : '0';
                final isFocused =
                    _selectedNode != null && identical(_selectedNode, c);
                // The legend is the same control as the slice: tapping either
                // reveals that folder in the tree.
                return InkWell(
                  borderRadius: BorderRadius.circular(4),
                  onTap: () => _revealNodeInTree(c),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      vertical: 3,
                      horizontal: 4,
                    ),
                    decoration: BoxDecoration(
                      color: isFocused
                          ? theme.colorScheme.primary.withValues(alpha: 0.10)
                          : null,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            color: color,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _displayName(l, c),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: isFocused
                                      ? FontWeight.w700
                                      : FontWeight.normal,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              _nodeDates(
                                l,
                                c,
                                TextStyle(
                                  fontSize: 11,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '$pct%  ${_fmt(c.sizeBytes)}',
                          style: TextStyle(
                            fontSize: 11,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Bottom action bar
  // ---------------------------------------------------------------------------

  Widget _buildBottomBar(
    ThemeData theme,
    AppLocalizations l, {
    bool showProgress = true,
  }) {
    final root = _rootNode;
    if (root != null) _ensureCleanerAggregates(root);
    final junkBytes = root == null ? 0 : _cachedJunkBytes;
    final selectedBytes = _selectedJunkBytes(root);
    final cleaningBytes = _activeCleanupBytes;

    if (_isCleaningJunk && showProgress && !_reviewMode) {
      // Drive the entire progress bar from the ValueNotifier so the disk
      // tree and pie chart panels (sitting in the same Scaffold) are NOT
      // rebuilt on every progress tick. This is what fixes the visible
      // stutter on the bar.
      final progressBar = ValueListenableBuilder<_CleanProgressSnapshot>(
        key: const ValueKey('cleaner-cleaning-progress'),
        valueListenable: _cleanProgress,
        builder: (context, snap, _) {
          final progressValue = snap.fraction;
          final progressPercent = progressValue == null
              ? null
              : (progressValue * 100).toStringAsFixed(0);
          final isPreparing = snap.total == 0;
          return Container(
            padding: const EdgeInsets.fromLTRB(
              CbSpacing.lg,
              CbSpacing.md,
              CbSpacing.lg,
              CbSpacing.md,
            ),
            decoration: CbDecorations.bar(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                CleanerScanStrip(
                  title: isPreparing
                      ? l.diskCleanerPreparingFiles
                      : (snap.status.isEmpty
                            ? l.diskCleanerCleaning
                            : snap.status),
                  trailing: isPreparing || progressPercent == null
                      ? null
                      : '$progressPercent% · '
                            '${snap.total - snap.done} ${l.diskCleanerRemaining}',
                  path: isPreparing
                      ? (snap.currentPath.isEmpty
                            ? l.diskCleanerScanningSelectedDirs
                            : l.diskCleanerScanningPath(snap.currentPath))
                      : snap.isFinishing
                      ? null
                      : (snap.currentPath.isEmpty
                            ? l.diskCleanerDeletingJunkHint
                            : snap.currentPath),
                  value: progressValue,
                ),
                const SizedBox(height: CbSpacing.sm),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (_cleanupCount > 1)
                      _buildProgressStatChip(
                        theme: theme,
                        icon: PhosphorIconsLight.listNumbers,
                        label: l.diskCleanerQueuedCleanups(_cleanupCount - 1),
                      ),
                    _buildProgressStatChip(
                      theme: theme,
                      icon: _activeCleanupPermanent
                          ? PhosphorIconsLight.trash
                          : PhosphorIconsLight.recycle,
                      label: _activeCleanupPermanent
                          ? l.diskCleanerPermanentDeleteLabel
                          : (!Platform.isWindows
                                ? l.trashBin
                                : l.diskCleanerRecycleBinLabel),
                    ),
                    _buildProgressStatChip(
                      theme: theme,
                      icon: PhosphorIconsLight.chartBar,
                      // The Recycle Bin counts a folder's files before it
                      // moves the folder; show that count while it runs.
                      label: isPreparing || snap.counted > 0
                          ? l.diskCleanerPreparingProgress(
                              isPreparing ? snap.done : snap.counted,
                            )
                          : l.diskCleanerProcessedCount(snap.done, snap.total),
                    ),
                    _buildProgressStatChip(
                      theme: theme,
                      icon: PhosphorIconsLight.hardDrive,
                      // Removed so far, live, out of what is being removed.
                      label: snap.totalBytes > 0
                          ? '${_fmt(snap.doneBytes)} / ${_fmt(snap.totalBytes)}'
                          : _fmt(cleaningBytes),
                    ),
                    if (progressPercent != null)
                      _buildProgressStatChip(
                        theme: theme,
                        icon: PhosphorIconsLight.percent,
                        label: '$progressPercent%',
                      ),
                  ],
                ),
              ],
            ),
          );
        },
      );
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [progressBar, _buildBottomBar(theme, l, showProgress: false)],
      );
    }

    final selectionStatus = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(PhosphorIconsLight.broom, size: 18, color: Colors.orange.shade700),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            _reviewMode
                ? l.diskCleanerReviewModeSelected(_fmt(selectedBytes))
                : l.diskCleanerSelectedBytes(
                    _fmt(selectedBytes),
                    _fmt(junkBytes),
                  ),
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );

    final reviewActions = <Widget>[
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(shape: _cleanerButtonShape),
        onPressed: () {
          setState(() {
            _reviewMode = false;
            _flatRowsValid = false;
          });
          _publishCleanerScanContext();
        },
        icon: const Icon(PhosphorIconsLight.arrowLeft, size: 14),
        label: Text(l.diskCleanerBackToResults),
      ),
      if (_aiAvailable)
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(shape: _cleanerButtonShape),
          onPressed: _askAiReviewPending,
          icon: const Icon(PhosphorIconsLight.sparkle, size: 14),
          label: Text(l.diskCleanerReviewByAgent),
        ),
      SegmentedButton<_CleanDeleteMode>(
        segments: [
          ButtonSegment<_CleanDeleteMode>(
            value: _CleanDeleteMode.recycleBin,
            icon: const Icon(PhosphorIconsLight.recycle, size: 14),
            label: Text(_trashAction(l)),
          ),
          ButtonSegment<_CleanDeleteMode>(
            value: _CleanDeleteMode.permanent,
            icon: const Icon(PhosphorIconsLight.trash, size: 14),
            label: Text(l.diskCleanerPermanentDelete),
          ),
        ],
        selected: {_selectedCleanMode},
        style: ButtonStyle(
          foregroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
            if (states.contains(WidgetState.selected)) return Colors.white;
            return theme.colorScheme.onSurface;
          }),
          backgroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
            if (!states.contains(WidgetState.selected)) {
              return context.cbColors.fill;
            }
            return _selectedCleanMode == _CleanDeleteMode.permanent
                ? Colors.red.shade700
                : theme.colorScheme.primary;
          }),
          shape: WidgetStatePropertyAll<OutlinedBorder>(_cleanerButtonShape),
        ),
        onSelectionChanged: (selection) {
          if (selection.isEmpty) return;
          setState(() => _selectedCleanMode = selection.first);
        },
        showSelectedIcon: false,
      ),
      FilledButton.icon(
        key: const ValueKey('cleaner-confirm-clean'),
        style: FilledButton.styleFrom(
          backgroundColor: _selectedCleanMode == _CleanDeleteMode.permanent
              ? Colors.red.shade700
              : Colors.orange.shade700,
          foregroundColor: Colors.white,
          shape: _cleanerButtonShape,
        ),
        onPressed: _confirmCleanFromReview,
        icon: Icon(
          _selectedCleanMode == _CleanDeleteMode.permanent
              ? PhosphorIconsLight.trash
              : PhosphorIconsLight.recycle,
          size: 16,
        ),
        label: Text(
          _selectedCleanMode == _CleanDeleteMode.permanent
              ? l.diskCleanerDeletePermanentlyButton(_fmt(selectedBytes))
              : _trashActionWithSize(l, _fmt(selectedBytes)),
        ),
      ),
    ];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: CbDecorations.bar(context),
      child: _reviewMode
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                selectionStatus,
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.end,
                  children: reviewActions,
                ),
              ],
            )
          : Row(
              children: [
                Expanded(child: selectionStatus),
                const SizedBox(width: 12),
                FilledButton.icon(
                  key: const ValueKey<String>('cleaner-review-and-clean'),
                  style: FilledButton.styleFrom(shape: _cleanerButtonShape),
                  onPressed: selectedBytes > 0 ? _enterReviewMode : null,
                  icon: const Icon(PhosphorIconsLight.eye, size: 18),
                  label: Text(l.diskCleanerReviewAndClean(_fmt(selectedBytes))),
                ),
              ],
            ),
    );
  }

  Widget _buildProgressStatChip({
    required ThemeData theme,
    required IconData icon,
    required String label,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: CbDecorations.card(context, radius: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 6),
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  /// Sum of exact canonical cleanup targets without walking the scan tree.
  int _selectedJunkBytes(DiskTreeNode? root) {
    if (root == null) return 0;
    return _selectedTreeTargets.fold<int>(
      0,
      (total, node) => total + node.sizeBytes,
    );
  }

  void _enterReviewMode({List<JunkItem>? exactCleanableItems}) {
    // Build pending items list from selected tree nodes so AI tool + cleanup
    // helpers have data ready. The tree itself is filtered via _reviewMode
    // flag — no separate page, no rebuild.
    final items =
        exactCleanableItems ??
        _selectedTreeNodes()
            .map(
              (node) => JunkItem(
                path: node.fullPath,
                sizeBytes: node.sizeBytes,
                fileCount: node.fileCount,
                categoryId: node.junkCategoryId ?? 'selected_item',
                // Tree selections are explicit user choices, so deleting a
                // selected directory should delete the directory itself, not
                // only its contents. `isContainerOnly` is reserved for
                // scanner rules such as empty-only cache folders.
                isContainerOnly: false,
                isUserSelected: true,
              ),
            )
            .toList(growable: false);
    if (items.isEmpty) return;

    final root = _rootNode;
    if (root != null) {
      DiskTreeSelection.expandAncestorsOfSelection(root);
    }
    _rebuildReviewVisibleTreePaths();
    final totalBytes = items.fold<int>(0, (s, i) => s + i.sizeBytes);
    setState(() {
      _pendingCleanItems = items;
      _pendingCleanBytes = totalBytes;
      _reviewMode = true;
      _flatRowsValid = false;
    });
    _service.pendingCleanupItems = items;
    _service.pendingCleanupBytes = totalBytes;
    _publishCleanerScanContext();
  }

  /// Current free bytes on the selected drive, or null if it can't be read.
  Future<int?> _currentFreeBytes() async {
    final drivePath = _selectedDrive;
    if (drivePath == null) return null;
    try {
      final drives = await _service.getDriveSpace();
      for (final drive in drives) {
        if (drive.path == drivePath) return drive.freeBytes;
      }
    } catch (error) {
      debugPrint('Unable to read drive free space: $error');
    }
    return null;
  }

  /// Re-reads free space after a cleanup so the cleaned screen can show the
  /// real before/after, not just the sum of the deleted file sizes.
  Future<void> _refreshFreeSpaceAfterClean() async {
    final free = await _currentFreeBytes();
    if (!mounted || free == null) return;
    setState(() {
      _freeBytesAfterClean = free;
      _drives = _drives
          .map(
            (d) => d.path == _selectedDrive
                ? DriveSpace(
                    path: d.path,
                    label: d.label,
                    totalBytes: d.totalBytes,
                    freeBytes: free,
                    requiresAdmin: d.requiresAdmin,
                  )
                : d,
          )
          .toList(growable: false);
    });
  }

  /// Localised title for a junk category, falling back to the English
  /// [CleanerCategory.displayName] for categories with no translation yet.
  static String _junkCategoryTitle(AppLocalizations l, String categoryId) {
    switch (categoryId) {
      case 'windows_temp':
        return l.diskCleanerCategoryWindowsTemp;
      case 'browser_cache':
        return l.diskCleanerCategoryBrowserCache;
      case 'recycle_bin':
        return l.diskCleanerCategoryRecycleBin;
      case 'thumbnail_cache':
        return l.diskCleanerCategoryThumbnailCache;
      case 'app_cache':
        return l.diskCleanerCategoryAppCache;
      case 'crash_dumps_logs':
        return l.diskCleanerCategoryCrashLogs;
      case 'windows_update_cache':
        return l.diskCleanerCategoryWindowsUpdate;
      case 'prefetch':
        return l.diskCleanerCategoryPrefetch;
      case 'delivery_optimization':
        return l.diskCleanerCategoryDeliveryOptimization;
      case 'dev_cache':
        return l.diskCleanerCategoryDevCache;
      case 'system_cache':
        return l.diskCleanerCategorySystemCache;
      case 'package_download_cache':
        return l.diskCleanerCategoryPackageDownloads;
      case 'electron_cache':
        return l.diskCleanerCategoryElectronCache;
      case 'xcode_build_cache':
        return l.diskCleanerCategoryXcodeBuild;
      case 'xcode_junk':
        return l.diskCleanerCategoryXcodeJunk;
      case 'xcode_simulator_data':
        return l.diskCleanerCategoryXcodeSimulatorData;
      case 'old_downloads_review':
        return l.cleanerOldFilesTitle;
      default:
        return CleanerAuditLabels.title(l, categoryId) ??
            CleanerCategories.byId(categoryId)?.displayName ??
            categoryId;
    }
  }

  /// Plain-language answer to "why is this junk?", shown next to each item so
  /// the user can judge a deletion without opening the folder.
  static String _junkReason(AppLocalizations l, String? categoryId) {
    switch (categoryId) {
      case 'windows_temp':
        return l.diskCleanerReasonWindowsTemp;
      case 'browser_cache':
        return l.diskCleanerReasonBrowserCache;
      case 'recycle_bin':
        return l.diskCleanerReasonRecycleBin;
      case 'thumbnail_cache':
        return l.diskCleanerReasonThumbnailCache;
      case 'app_cache':
        return l.diskCleanerReasonAppCache;
      case 'crash_dumps_logs':
        return l.diskCleanerReasonCrashLogs;
      case 'windows_update_cache':
        return l.diskCleanerReasonWindowsUpdate;
      case 'prefetch':
        return l.diskCleanerReasonPrefetch;
      case 'delivery_optimization':
        return l.diskCleanerReasonDeliveryOptimization;
      case 'dev_cache':
        return l.diskCleanerReasonDevCache;
      case 'system_cache':
        return l.diskCleanerReasonSystemCache;
      case 'package_download_cache':
        return l.diskCleanerReasonPackageDownloads;
      case 'electron_cache':
        return l.diskCleanerReasonElectronCache;
      case 'xcode_build_cache':
        return l.diskCleanerReasonXcodeBuild;
      case 'xcode_junk':
        return l.diskCleanerReasonXcodeJunk;
      case 'xcode_simulator_data':
        return l.diskCleanerReasonXcodeSimulatorData;
      case 'old_downloads_review':
        return l.cleanerOldFilesDescription;
      default:
        return CleanerAuditLabels.reason(l, categoryId) ??
            l.diskCleanerReasonGeneric;
    }
  }

  Future<void> _confirmCleanFromReview() async {
    if (_selectedCleanMode == _CleanDeleteMode.permanent) {
      final confirmed = await _showPermanentDeleteDialog(
        itemCount: _pendingCleanItems.length,
        bytes: _pendingCleanBytes,
        fromRecycleBin: false,
      );
      if (confirmed != true) return;
    }
    setState(() {
      _reviewMode = false;
      _flatRowsValid = false;
    });
    await _cleanJunk(
      permanent: _selectedCleanMode == _CleanDeleteMode.permanent,
    );
  }

  /// Snapshots each approved batch before waiting for earlier cleanups. Paths
  /// stay reserved until completion, including parents/children, so repeated
  /// Delete presses cannot schedule overlapping destructive operations.
  Future<CleanReport?> _enqueueCleanup(
    List<JunkItem> requested,
    Future<CleanReport?> Function(List<JunkItem>) run,
  ) {
    final items = <JunkItem>[];
    for (final item in requested) {
      final key = CleanerPaths.key(item.path);
      if (_queuedCleanupAncestors.containsKey(key) ||
          CleanerPaths.ancestors(key).any(_queuedCleanupPaths.contains)) {
        continue;
      }
      _queuedCleanupPaths.add(key);
      for (final ancestor in CleanerPaths.ancestors(key)) {
        _queuedCleanupAncestors.update(
          ancestor,
          (count) => count + 1,
          ifAbsent: () => 1,
        );
      }
      items.add(item);
    }
    if (items.isEmpty) return Future<CleanReport?>.value();
    if (_cleanupCount == 0) {
      // The notifier still holds the previous run's final "100%" snapshot;
      // without this the bar shows it until the new batch's first tick.
      _cancelPendingCleanProgress();
      _cleanProgress.value = const _CleanProgressSnapshot();
    }
    setState(() {
      _cleanupCount++;
      _isCleaningJunk = true;
      _replaceTreeTargets(
        _selectedTreeTargets.where(
          (node) => !CleanerPaths.ancestors(
            node.fullPath,
          ).any(_queuedCleanupPaths.contains),
        ),
      );
      _flatRowsValid = false;
    });
    final completion = _cleanupTail.then((_) async {
      try {
        if (!mounted) return null;
        return await run(List<JunkItem>.unmodifiable(items));
      } finally {
        for (final item in items) {
          _queuedCleanupPaths.remove(CleanerPaths.key(item.path));
          for (final ancestor in CleanerPaths.ancestors(item.path)) {
            final count = _queuedCleanupAncestors[ancestor]!;
            if (count == 1) {
              _queuedCleanupAncestors.remove(ancestor);
            } else {
              _queuedCleanupAncestors[ancestor] = count - 1;
            }
          }
        }
        _cleanupCount--;
        if (mounted) setState(() => _isCleaningJunk = _cleanupCount > 0);
      }
    });
    // A failed batch must never prevent a later approved batch from running.
    _cleanupTail = completion.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return completion;
  }

  Future<void> _cleanJunk({required bool permanent}) async {
    final items = List<JunkItem>.of(_pendingCleanItems);
    if (items.isEmpty) return;
    setState(() {
      _pendingCleanItems = [];
      _pendingCleanBytes = 0;
    });
    _service.pendingCleanupItems = const [];
    _service.pendingCleanupBytes = 0;
    await _enqueueCleanup(
      items,
      (batch) => _runCleanJunk(batch, permanent: permanent),
    );
  }

  void _flushPendingCleanProgress() {
    _cleanProgressFlushTimer = null;
    final pending = _pendingCleanProgress;
    _pendingCleanProgress = null;
    if (pending == null || !mounted) return;
    _lastCleanProgressUiUpdate = DateTime.now();
    _cleanProgress.value = pending;
  }

  void _cancelPendingCleanProgress() {
    _cleanProgressFlushTimer?.cancel();
    _cleanProgressFlushTimer = null;
    _pendingCleanProgress = null;
  }

  Future<CleanReport?> _runCleanJunk(
    List<JunkItem> items, {
    required bool permanent,
  }) async {
    final l = AppLocalizations.of(context)!;
    // A batch queued behind another must not show that batch's final tick
    // while the free-space probe below runs.
    _cancelPendingCleanProgress();
    _cleanProgress.value = const _CleanProgressSnapshot();
    _freeBytesBeforeClean = await _currentFreeBytes();
    _freeBytesAfterClean = null;
    if (!mounted) return null;
    setState(() {
      _activeCleanupBytes = items.fold(0, (sum, item) => sum + item.sizeBytes);
      _activeCleanupPermanent = permanent;
      _cleanedSkippedInUseCount = 0;
      _cleanedSkippedByUserCount = 0;
      _skipAllDeleteFailures = false;
    });

    // Let Flutter paint the initial progress UI before the first native
    // delete batch starts. Without this, the bottom bar can stay visually at
    // 0 / N until the first chunk completes.
    await WidgetsBinding.instance.endOfFrame;
    _lastCleanProgressUiUpdate = DateTime.fromMillisecondsSinceEpoch(0);
    _cleanProgress.value = _CleanProgressSnapshot(
      status: permanent
          ? l.diskCleanerPermanentlyDeleting
          : (!Platform.isWindows
                ? l.moveToTrash
                : l.diskCleanerMovingToRecycleBin),
    );

    try {
      var doneBytes = 0;
      var totalBytes = 0;
      double? fraction;
      var counted = 0;
      final result = await _service.cleanJunk(
        items: items,
        permanent: permanent,
        onDeleteFailure: _promptDeleteFailureAction,
        // Called just before onProgress of the same update.
        onBytesProgress: (done, total) {
          doneBytes = done;
          totalBytes = total;
        },
        onShellProgress: (value, entries) {
          fraction = value;
          counted = entries;
        },
        onProgress: (done, total, currentPath) {
          if (!mounted) return;
          final snapshot = _CleanProgressSnapshot(
            done: done,
            total: total,
            doneBytes: doneBytes,
            totalBytes: totalBytes,
            shellFraction: fraction,
            counted: counted,
            // A tick without a path keeps showing the last file named.
            currentPath:
                currentPath ??
                (_pendingCleanProgress ?? _cleanProgress.value).currentPath,
            status: permanent
                ? l.diskCleanerPermanentlyDeleting
                : (!Platform.isWindows
                      ? l.moveToTrash
                      : l.diskCleanerMovingToRecycleBin),
          );
          final now = DateTime.now();
          final isFinal = total > 0 && done >= total;
          final isPreparing = total == 0;
          final elapsed = now.difference(_lastCleanProgressUiUpdate);
          if (!isFinal && !isPreparing && elapsed < _cleanProgressUiThrottle) {
            _pendingCleanProgress = snapshot;
            _cleanProgressFlushTimer ??= Timer(
              _cleanProgressUiThrottle - elapsed,
              _flushPendingCleanProgress,
            );
            return;
          }
          _cancelPendingCleanProgress();
          _lastCleanProgressUiUpdate = now;
          _cleanProgress.value = snapshot;
        },
      );
      _cancelPendingCleanProgress();

      if (!mounted) return result;
      final succeededSet = result.succeeded.toSet();

      // Deleting is over, but a large tree takes seconds to bring up to date;
      // say so instead of leaving the bar standing at 100%.
      final last = _cleanProgress.value;
      _cleanProgress.value = _CleanProgressSnapshot(
        done: last.done,
        total: last.total,
        doneBytes: last.doneBytes,
        totalBytes: last.totalBytes,
        status: l.diskCleanerUpdatingResults,
        isFinishing: true,
      );
      await _pruneCleanedFromTree(succeededSet);
      if (!mounted) return result;
      _appLeftoversCubit.removePaths(succeededSet);

      setState(() {
        _cleanedItems = const [];
        _cleanedFreedBytes = result.freedBytes;
        _cleanedFailureCount = result.failureCount;
        _cleanedSkippedInUseCount = result.skippedInUseCount;
        _cleanedSkippedByUserCount = result.skippedByUserCount;
        _lastCleanSuccessCount = result.successCount;
        _lastCleanWasPermanent = permanent;
        _cachedFlatRoot = null;
        _flatRowsValid = false;
      });
      unawaited(_refreshFreeSpaceAfterClean());
      if (result.skippedInUseCount > 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(
                context,
              )!.diskCleanerSkippedInUseSnack(result.skippedInUseCount),
            ),
          ),
        );
      } else if (result.skippedByUserCount > 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(
                context,
              )!.diskCleanerSkippedAfterFailureSnack(result.skippedByUserCount),
            ),
          ),
        );
      }
      return result;
    } catch (e) {
      _cancelPendingCleanProgress();
      if (!mounted) return null;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context)!.diskCleanerCleanupFailedMsg('$e'),
          ),
        ),
      );
      return null;
    }
  }

  /// Prunes deleted paths from the in-memory tree so returning to the results
  /// view shows the freed space without a re-scan.
  Future<void> _pruneCleanedFromTree(Set<String> succeededSet) async {
    final root = _rootNode;
    if (root == null || succeededSet.isEmpty) return;
    _agentInspectingNode = null;
    _agentReviewedItems.clear();
    _agentCheckedTargets.clear();
    final deletedUpper = succeededSet.map(CleanerPaths.key).toSet();
    final totals = await pruneCleanedDiskTree(root, succeededSet);
    if (!mounted || !identical(_rootNode, root)) return;
    await CleanerDashboard.prepareInsights(root);
    if (!mounted || !identical(_rootNode, root)) return;
    _cachedJunkBytes = totals.junkBytes;
    _cachedCleanableCount = totals.cleanableCount;
    _aggregateCacheRoot = root;
    // If the currently-viewed pie node was deleted, fall back to root.
    if (_selectedNode != null &&
        deletedUpper.any(
          (path) => CleanerPaths.contains(path, _selectedNode!.fullPath),
        )) {
      _selectedNode = _rootNode;
      _chartNode = _rootNode;
    }
    _selectedTreeTargets.removeWhere(
      (node) => deletedUpper.any(
        (path) => CleanerPaths.contains(path, node.fullPath),
      ),
    );
    for (final target in _selectedTreeTargets) {
      target.isSelectedForDeletion = true;
    }
    _rebuildReviewVisibleTreePaths();
    _publishTreeSelection();
    if (_selectionAnchorPath != null &&
        deletedUpper.contains(CleanerPaths.key(_selectionAnchorPath!))) {
      _selectionAnchorPath = null;
    }
  }

  /// Moves items checked outside the Disk usage tree (leftover app data) to
  /// the Recycle Bin / Trash through the same guarded pipeline.
  Future<CleanReport?> _cleanSelectedItems(
    List<JunkItem> items,
    void Function(int done, int total, String? path) onProgress, {
    bool autoSkipFailures = false,
  }) => _enqueueCleanup(
    items,
    (batch) => _runSelectedCleanup(
      batch,
      onProgress,
      autoSkipFailures: autoSkipFailures,
    ),
  );

  Future<CleanReport?> _runSelectedCleanup(
    List<JunkItem> items,
    void Function(int done, int total, String? path) onProgress, {
    required bool autoSkipFailures,
  }) async {
    setState(() {
      _activeCleanupBytes = items.fold(0, (sum, item) => sum + item.sizeBytes);
      _activeCleanupPermanent = false;
    });
    _cleanProgress.value = const _CleanProgressSnapshot();
    _skipAllDeleteFailures = autoSkipFailures;
    try {
      final result = await _service.cleanJunk(
        items: items,
        permanent: false,
        onDeleteFailure: _promptDeleteFailureAction,
        onProgress: (done, total, path) {
          onProgress(done, total, path);
          if (mounted) {
            _cleanProgress.value = _CleanProgressSnapshot(
              done: done,
              total: total,
              currentPath: path ?? '',
            );
          }
        },
      );
      if (!mounted) return result;
      _appLeftoversCubit.removePaths(result.succeeded);
      await _pruneCleanedFromTree(result.succeeded.toSet());
      if (!mounted) return result;
      setState(() {
        _cachedFlatRoot = null;
        _flatRowsValid = false;
      });
      unawaited(_refreshFreeSpaceAfterClean());
      if (result.skippedInUseCount > 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(
                context,
              )!.diskCleanerSkippedInUseSnack(result.skippedInUseCount),
            ),
          ),
        );
      }
      return result;
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(
                context,
              )!.diskCleanerCleanupFailedMsg('$error'),
            ),
          ),
        );
      }
      return null;
    } finally {
      // Later deletes must prompt again.
      _skipAllDeleteFailures = false;
    }
  }

  Future<void> _permanentDeleteCleaned() async {
    if (_isPermanentDeleting) return;
    if (_cleanedItems.isEmpty) return;

    final confirmed = await _showPermanentDeleteDialog(
      itemCount: _cleanedItems.length,
      bytes: _cleanedFreedBytes,
      fromRecycleBin: true,
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _isPermanentDeleting = true;
      _skipAllDeleteFailures = false;
      _permanentDone = 0;
      _permanentTotal = _cleanedItems.length;
    });

    try {
      // Re-scan Recycle Bin to find current entries that match our cleaned
      // paths, so we can permanent-delete them via the Recycle Bin API.
      final binReport = await _service.scanJunk(
        drivePaths: [_selectedDrive ?? 'C:\\'],
        categoryIds: const ['recycle_bin'],
      );
      if (!mounted) return;

      final originalPaths = _cleanedItems
          .map((i) => i.path.toUpperCase())
          .toSet();
      final toDelete = binReport.allItems.where((i) {
        final orig = (i.originalPath ?? '').toUpperCase();
        return originalPaths.contains(orig);
      }).toList();

      // If we couldn't match against the bin (e.g. user emptied externally),
      // fall back to direct permanent delete of the cleaned paths if they
      // still exist on disk.
      final items = toDelete.isEmpty ? _cleanedItems : toDelete;

      final result = await _service.cleanJunk(
        items: items,
        permanent: true,
        onDeleteFailure: _promptDeleteFailureAction,
        onProgress: (done, total, currentPath) {
          if (!mounted) return;
          setState(() {
            _permanentDone = done;
            _permanentTotal = total;
          });
        },
      );

      if (!mounted) return;
      setState(() {
        _isPermanentDeleting = false;
        _cleanedItems = [];
        _cleanedFreedBytes = result.freedBytes;
        _cleanedFailureCount = result.failureCount;
        _cleanedSkippedInUseCount = result.skippedInUseCount;
        _cleanedSkippedByUserCount = result.skippedByUserCount;
        _lastCleanSuccessCount = result.successCount;
        _lastCleanWasPermanent = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.skippedInUseCount > 0
                ? AppLocalizations.of(
                    context,
                  )!.diskCleanerPermanentDeletedWithInUse(
                    result.successCount,
                    _fmt(result.freedBytes),
                    result.skippedInUseCount,
                  )
                : result.skippedByUserCount > 0
                ? AppLocalizations.of(
                    context,
                  )!.diskCleanerPermanentDeletedWithSkipped(
                    result.successCount,
                    _fmt(result.freedBytes),
                    result.skippedByUserCount,
                  )
                : AppLocalizations.of(
                    context,
                  )!.diskCleanerPermanentDeletedSuccess(
                    result.successCount,
                    _fmt(result.freedBytes),
                  ),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isPermanentDeleting = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(
              context,
            )!.diskCleanerPermanentDeleteFailedMsg('$e'),
          ),
        ),
      );
    }
  }

  Future<bool?> _showPermanentDeleteDialog({
    required int itemCount,
    required int bytes,
    required bool fromRecycleBin,
  }) {
    final l = AppLocalizations.of(context)!;
    final content = fromRecycleBin
        ? l.diskCleanerPermanentDeleteFromBinContent(itemCount, _fmt(bytes))
        : l.diskCleanerPermanentDeleteSelectedContent(itemCount, _fmt(bytes));

    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.diskCleanerPermanentDeleteConfirmTitle),
        content: Text(content),
        actions: [
          TextButton(
            style: TextButton.styleFrom(shape: _cleanerButtonShape),
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l.cancel),
          ),
          FilledButton(
            autofocus: true,
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              foregroundColor: Colors.white,
              shape: _cleanerButtonShape,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l.diskCleanerPermanentDeleteLabel),
          ),
        ],
      ),
    );
  }

  Future<CleanFailureAction> _promptDeleteFailureAction(
    CleanFailureDetails details,
  ) async {
    if (!mounted) return CleanFailureAction.skip;
    if (_skipAllDeleteFailures) return CleanFailureAction.skipAll;

    // Reflect "waiting for decision" state in the progress notifier so the
    // bottom bar updates without rebuilding the whole screen.
    final l = AppLocalizations.of(context)!;
    // Take any throttled tick now, or its timer would overwrite the
    // "waiting for decision" status while the dialog is open.
    final prev = _pendingCleanProgress ?? _cleanProgress.value;
    _cancelPendingCleanProgress();
    _cleanProgress.value = _CleanProgressSnapshot(
      done: prev.done,
      total: prev.total,
      doneBytes: prev.doneBytes,
      totalBytes: prev.totalBytes,
      shellFraction: prev.shellFraction,
      currentPath: details.item.path,
      status: l.diskCleanerWaitingDecision,
    );

    final fileName = _fileBasename(details.item.path);
    final actionLabel = details.permanent
        ? l.diskCleanerPermanentDeleteLabel
        : (!Platform.isWindows ? l.trashBin : l.diskCleanerRecycleBinLabel);
    final reasonText = details.isInUse
        ? l.diskCleanerFileInUse
        : details.canRetryAsAdministrator
        ? l.accessDeniedAdminMessage(details.item.path)
        : details.reason;

    var skipAll = false;
    final action =
        await showDialog<CleanFailureAction>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => StatefulBuilder(
            builder: (ctx, setDialogState) => AlertDialog(
              title: Text('${l.delete}: $actionLabel'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    fileName,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  SelectableText(
                    details.item.path,
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  Text(reasonText),
                  if (details.isInUse) ...[
                    const SizedBox(height: 8),
                    Text(
                      l.diskCleanerRetryInUseHint,
                      style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                        color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  if (details.blockedPath != null &&
                      details.blockedPath != details.item.path) ...[
                    const SizedBox(height: 8),
                    Text(
                      '${l.diskCleanerBlockedBy} ${details.blockedPath}',
                      style: Theme.of(ctx).textTheme.bodySmall,
                    ),
                  ],
                  const SizedBox(height: 12),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: skipAll,
                    onChanged: (value) {
                      setDialogState(() => skipAll = value ?? false);
                    },
                    title: Text(l.diskCleanerSkipAllRemaining),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  style: TextButton.styleFrom(shape: _cleanerButtonShape),
                  onPressed: () {
                    if (skipAll) {
                      _skipAllDeleteFailures = true;
                      Navigator.of(ctx).pop(CleanFailureAction.skipAll);
                      return;
                    }
                    Navigator.of(ctx).pop(CleanFailureAction.skip);
                  },
                  child: Text(l.diskCleanerSkip),
                ),
                if (!details.isInUse)
                  FilledButton(
                    style: FilledButton.styleFrom(shape: _cleanerButtonShape),
                    onPressed: () => Navigator.of(ctx).pop(
                      details.canRetryAsAdministrator
                          ? CleanFailureAction.retryAsAdministrator
                          : CleanFailureAction.retry,
                    ),
                    child: Text(
                      details.canRetryAsAdministrator
                          ? '${l.retry} (${l.adminAccess})'
                          : l.diskCleanerTryAgain,
                    ),
                  ),
              ],
            ),
          ),
        ) ??
        CleanFailureAction.skip;

    // Reset the "Waiting for your decision..." status set when the dialog
    // opened. We MUST NOT use setState here — the cleaner screen is
    // ~3000 lines and rebuilding it (including the disk tree and pie
    // chart) right after the dialog closes is what was visibly freezing
    // the UI when users tapped Skip while Skip all was active. Push the
    // status back into the throttled progress notifier instead so only
    // the bottom progress bar repaints.
    if (mounted) {
      final prev = _cleanProgress.value;
      _cleanProgress.value = _CleanProgressSnapshot(
        done: prev.done,
        total: prev.total,
        doneBytes: prev.doneBytes,
        totalBytes: prev.totalBytes,
        shellFraction: prev.shellFraction,
        currentPath: prev.currentPath,
        status: details.permanent
            ? l.diskCleanerPermanentlyDeleting
            : (!Platform.isWindows
                  ? l.moveToTrash
                  : l.diskCleanerMovingToRecycleBin),
      );
    }

    return action;
  }
  // ---------------------------------------------------------------------------
  // Cleaned phase — list of files moved to Recycle Bin + permanent delete
  // ---------------------------------------------------------------------------

  /// Closes the loop after a cleanup: shows the drive's free space before and
  /// after, and what has been growing since the previous scan — so the screen
  /// answers "what changed, and what should I watch" instead of just "done".
  Widget _buildCleanedOutcomeCard(ThemeData theme, AppLocalizations l) {
    final before = _freeBytesBeforeClean;
    final after = _freeBytesAfterClean;
    final growth = _recentFolderGrowth.take(3).toList(growable: false);
    final hasFreeSpaceDelta = before != null && after != null && after > before;
    if (!hasFreeSpaceDelta && growth.isEmpty) return const SizedBox.shrink();

    final drive = _selectedDrive;
    DriveSpace? driveSpace;
    for (final candidate in _drives) {
      if (candidate.path == drive) {
        driveSpace = candidate;
        break;
      }
    }

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: CbDecorations.card(context, radius: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasFreeSpaceDelta) ...[
            Row(
              children: [
                Icon(
                  PhosphorIconsLight.hardDrive,
                  size: 16,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l.diskCleanerFreeSpaceBeforeAfter(
                      _fmt(before),
                      _fmt(after),
                    ),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            if (driveSpace != null && driveSpace.totalBytes > 0) ...[
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: _driveUsedFraction(driveSpace),
                  minHeight: 6,
                  backgroundColor: theme.colorScheme.onSurface.withValues(
                    alpha: 0.10,
                  ),
                  valueColor: AlwaysStoppedAnimation<Color>(
                    theme.colorScheme.primary,
                  ),
                ),
              ),
            ],
          ],
          if (hasFreeSpaceDelta && growth.isNotEmpty) const Divider(height: 20),
          if (growth.isNotEmpty) ...[
            Row(
              children: [
                Icon(
                  PhosphorIconsLight.trendUp,
                  size: 15,
                  color: theme.colorScheme.tertiary,
                ),
                const SizedBox(width: 8),
                Text(
                  l.diskCleanerGrowthWatchTitle,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            for (final folder in growth)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  l.diskCleanerGrowthWatchLine(
                    folder.path,
                    _fmt(folder.increasedBytes),
                  ),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildCleaned(ThemeData theme, AppLocalizations l) {
    final successCount = _lastCleanWasPermanent
        ? _lastCleanSuccessCount
        : _cleanedItems.length;
    return Column(
      key: const ValueKey('cleaned'),
      children: [
        // Top bar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              const Icon(
                PhosphorIconsLight.checkCircle,
                size: 20,
                color: Colors.green,
              ),
              const SizedBox(width: 10),
              Text(
                l.diskCleanerCleanDone,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.green.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  l.diskCleanerFreedBadge(
                    _fmt(_cleanedFreedBytes),
                    successCount,
                  ),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.green.shade700,
                  ),
                ),
              ),
              if (_cleanedFailureCount > 0) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    l.diskCleanerFailedBadge(_cleanedFailureCount),
                    style: TextStyle(fontSize: 11, color: Colors.red.shade700),
                  ),
                ),
              ],
              if (_cleanedSkippedInUseCount > 0) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.orange.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    l.diskCleanerInUseBadge(_cleanedSkippedInUseCount),
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.orange.shade800,
                    ),
                  ),
                ),
              ],
              if (_cleanedSkippedByUserCount > 0) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    l.diskCleanerSkippedBadge(_cleanedSkippedByUserCount),
                    style: TextStyle(
                      fontSize: 11,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
              const Spacer(),
              if (_rootNode != null) ...[
                FilledButton.tonalIcon(
                  key: const ValueKey('cleaner-continue-results'),
                  style: FilledButton.styleFrom(shape: _cleanerButtonShape),
                  onPressed: _continueToResults,
                  icon: const Icon(PhosphorIconsLight.arrowLeft, size: 16),
                  label: Text(l.diskCleanerContinue),
                ),
                const SizedBox(width: 8),
              ],
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(shape: _cleanerButtonShape),
                onPressed: () {
                  setState(() {
                    _cleanedItems = [];
                    _cleanedSkippedInUseCount = 0;
                    _cleanedSkippedByUserCount = 0;
                    _phase = _Phase.setup;
                  });
                  _startScan(forceRefresh: true);
                },
                icon: const Icon(
                  PhosphorIconsLight.arrowCounterClockwise,
                  size: 16,
                ),
                label: Text(l.diskCleanerScanAgain),
              ),
            ],
          ),
        ),
        _buildCleanedOutcomeCard(theme, l),
        if (_cleanedSkippedInUseCount > 0)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: CbDecorations.tint(context, Colors.orange, radius: 8),
            child: Row(
              children: [
                Icon(
                  PhosphorIconsLight.warning,
                  size: 16,
                  color: Colors.orange.shade800,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l.diskCleanerSkippedInUseBanner(_cleanedSkippedInUseCount),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Colors.orange.shade900,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (_cleanedSkippedByUserCount > 0)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: CbDecorations.card(context, radius: 8),
            child: Row(
              children: [
                Icon(
                  PhosphorIconsLight.arrowRight,
                  size: 16,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l.diskCleanerSkippedByUserBanner(
                      _cleanedSkippedByUserCount,
                    ),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        const Divider(height: 1),

        if (_lastCleanWasPermanent) ...[
          Expanded(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    PhosphorIconsLight.trash,
                    size: 48,
                    color: Colors.red.shade700,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    l.diskCleanerDeletedPermanentlyBody(successCount),
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    l.diskCleanerFreedSpace(_fmt(_cleanedFreedBytes)),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: CbDecorations.bar(context),
            child: Row(
              children: [
                Icon(
                  PhosphorIconsLight.trash,
                  size: 18,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Text(
                  l.diskCleanerPermanentDeleteFinished(successCount),
                  style: theme.textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        ] else ...[
          // Column header
          Container(
            color: theme.colorScheme.surfaceContainerHighest.withValues(
              alpha: 0.4,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Text(
                    l.diskCleanerColumnFileName,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Expanded(
                  flex: 4,
                  child: Text(
                    l.diskCleanerColumnPath,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                SizedBox(
                  width: 80,
                  child: Text(
                    l.diskCleanerColumnSize,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                    textAlign: TextAlign.right,
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 100,
                  child: Text(
                    l.diskCleanerColumnCategory,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // File list
          Expanded(
            child: _cleanedItems.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          PhosphorIconsLight.checkCircle,
                          size: 48,
                          color: Colors.green,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          l.diskCleanerRecycleBinEmpty,
                          style: theme.textTheme.titleSmall,
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    itemCount: _cleanedItems.length,
                    itemExtent: 34,
                    itemBuilder: (context, index) {
                      final item = _cleanedItems[index];
                      final fileName = _fileBasename(item.path);
                      final dirPath = _fileParentDir(item.path);
                      final isEven = index % 2 == 0;

                      return Container(
                        color: isEven
                            ? Colors.transparent
                            : theme.colorScheme.surfaceContainerHighest
                                  .withValues(alpha: 0.15),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(
                          children: [
                            // File name
                            Expanded(
                              flex: 3,
                              child: Row(
                                children: [
                                  Icon(
                                    PhosphorIconsLight.recycle,
                                    size: 13,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      fileName,
                                      style: const TextStyle(fontSize: 12),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            // Path
                            Expanded(
                              flex: 4,
                              child: Text(
                                dirPath,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            // Size
                            SizedBox(
                              width: 80,
                              child: Text(
                                _fmt(item.sizeBytes),
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                                textAlign: TextAlign.right,
                              ),
                            ),
                            const SizedBox(width: 12),
                            // Category
                            SizedBox(
                              width: 100,
                              child: Text(
                                item.categoryId,
                                style: TextStyle(
                                  fontSize: 10,
                                  color: Colors.orange.shade700,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),

          // Bottom bar: permanent delete
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: CbDecorations.bar(context),
            child: Row(
              children: [
                Icon(
                  PhosphorIconsLight.recycle,
                  size: 18,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Text(
                  _isPermanentDeleting
                      ? l.diskCleanerPermanentDeletingProgress(
                          _permanentDone,
                          _permanentTotal,
                        )
                      : l.diskCleanerItemsInRecycleBin(
                          _cleanedItems.length,
                          _fmt(_cleanedFreedBytes),
                        ),
                  style: theme.textTheme.bodyMedium,
                ),
                if (_isPermanentDeleting) ...[
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 120,
                    child: CleanerProgressBar(
                      value: _permanentDone == 0
                          ? null
                          : _permanentTotal > 0
                          ? _permanentDone / _permanentTotal
                          : null,
                    ),
                  ),
                ],
                const Spacer(),
                if (_cleanedItems.isNotEmpty && Platform.isMacOS)
                  OutlinedButton.icon(
                    onPressed: MacosCleanerPlatform.openTrash,
                    icon: const Icon(PhosphorIconsLight.trash, size: 16),
                    label: Text('${l.open} ${l.trashBin}'),
                  ),
                if (_cleanedItems.isNotEmpty && Platform.isWindows)
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.red.shade700,
                      shape: _cleanerButtonShape,
                      padding: const EdgeInsets.symmetric(
                        vertical: 10,
                        horizontal: 16,
                      ),
                    ),
                    onPressed: !_isPermanentDeleting
                        ? _permanentDeleteCleaned
                        : null,
                    icon: _isPermanentDeleting
                        ? const AppWaveLoader(size: 22, color: Colors.white)
                        : const Icon(PhosphorIconsLight.trash, size: 16),
                    label: Text(
                      _isPermanentDeleting
                          ? l.diskCleanerDeletingLabel
                          : l.diskCleanerPermanentDeleteLabel,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  static String _trashAction(AppLocalizations l) =>
      !Platform.isWindows ? l.moveToTrash : l.diskCleanerMoveToRecycleBin;

  static String _trashActionWithSize(AppLocalizations l, String size) =>
      !Platform.isWindows
      ? '${l.moveToTrash} ($size)'
      : l.diskCleanerMoveToRecycleBinButton(size);

  static String _fileBasename(String path) {
    final i = path.lastIndexOf(RegExp(r'[\\/]'));
    return i < 0 ? path : path.substring(i + 1);
  }

  static String _fileParentDir(String path) {
    final i = path.lastIndexOf(RegExp(r'[\\/]'));
    return i > 0 ? path.substring(0, i) : path;
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  Widget _buildAcrylicChip({
    required ThemeData theme,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
        child: Material(
          color: theme.colorScheme.surfaceContainerHighest.withValues(
            alpha: 0.5,
          ),
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 16, color: theme.colorScheme.primary),
                  const SizedBox(width: 8),
                  Text(
                    label,
                    style: TextStyle(color: theme.colorScheme.primary),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static Color _pieColor(int index) {
    const colors = [
      Color(0xFF4CAF50),
      Color(0xFF2196F3),
      Color(0xFF9C27B0),
      Color(0xFFFF9800),
      Color(0xFF00BCD4),
      Color(0xFFE91E63),
      Color(0xFF8BC34A),
      Color(0xFF3F51B5),
      Color(0xFFCDDC39),
      Color(0xFF795548),
    ];
    return colors[index % colors.length];
  }

  static String _fmt(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  static String _formatInsightDate(DateTime date) {
    final local = date.toLocal();
    String twoDigits(int value) => value.toString().padLeft(2, '0');
    return '${local.year}-${twoDigits(local.month)}-${twoDigits(local.day)}';
  }

  Future<void> _refreshNodeSubtree(DiskTreeNode node) async {
    if (_isRefreshingNode || node.fullPath.isEmpty) return;

    final root = _rootNode;
    if (root == null) return;

    setState(() {
      _isRefreshingNode = true;
    });
    _publishCleanerScanContext();

    try {
      final expandedPaths = _collectExpandedPaths(node);
      final selectedPaths = _collectSelectedPaths(node);
      final handle = await _service.scanFullDisk(drivePath: node.fullPath);
      final result = await handle.future;
      _service.markJunkNodes(result.root);
      _applyExpandedPaths(result.root, expandedPaths);
      _applySelectedPaths(result.root, selectedPaths);

      if (!mounted) return;

      setState(() {
        _copyNodeData(node, result.root);
        _agentInspectingNode = null;
        _agentReviewedItems.clear();
        _agentCheckedTargets.clear();
        _recalculateTreeStats(root);
        _service.markJunkNodes(root);
        _aggregateCacheRoot = null;
        if (_selectedNode?.fullPath == node.fullPath) {
          _selectedNode = node;
        }
        _cachedFlatRoot = null;
        _flatRowsValid = false;
      });
      _replaceTreeTargets(DiskTreeSelection.collectDeletionTargets(root));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr.cleanerRefreshFailed(e.toString()))),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isRefreshingNode = false;
        });
        _publishCleanerScanContext();
      }
    }
  }

  Set<String> _collectSelectedPaths(DiskTreeNode node) {
    final paths = <String>{};

    void visit(DiskTreeNode current) {
      if (current.isSelectedForDeletion && current.fullPath.isNotEmpty) {
        paths.add(CleanerPaths.key(current.fullPath));
      }
      for (final child in current.children) {
        visit(child);
      }
    }

    visit(node);
    return paths;
  }

  void _applySelectedPaths(DiskTreeNode node, Set<String> paths) {
    node.isSelectedForDeletion = paths.contains(
      CleanerPaths.key(node.fullPath),
    );
    for (final child in node.children) {
      _applySelectedPaths(child, paths);
    }
  }

  void _copyNodeData(DiskTreeNode target, DiskTreeNode source) {
    target.sizeBytes = source.sizeBytes;
    target.fileCount = source.fileCount;
    target.newestFileModifiedMs = source.newestFileModifiedMs;
    target.junkCategoryId = source.junkCategoryId;
    target.isSelectedForDeletion = source.isSelectedForDeletion;
    target.replaceChildren(source.children);
  }

  void _recalculateTreeStats(DiskTreeNode node) {
    if (node.isFile) return;

    var totalBytes = 0;
    var totalFiles = 0;
    for (final child in node.children) {
      if (!child.isFile) {
        _recalculateTreeStats(child);
      }
      totalBytes += child.sizeBytes;
      totalFiles += child.fileCount;
    }
    node.sizeBytes = totalBytes;
    node.fileCount = totalFiles;
    node.updateNewestFileFromChildren();
  }

  Future<void> _showNodeProperties(DiskTreeNode node) async {
    final l10n = AppLocalizations.of(context)!;
    final entity = node.isFile ? File(node.fullPath) : Directory(node.fullPath);

    try {
      final stat = await entity.stat();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(l10n.properties),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _nodePropertyRow(l10n.fileName, node.name),
                const Divider(),
                _nodePropertyRow(l10n.filePath, node.fullPath),
                const Divider(),
                _nodePropertyRow(l10n.columnSize, _fmt(node.sizeBytes)),
                const Divider(),
                _nodePropertyRow(l10n.files, '${node.fileCount}'),
                const Divider(),
                _nodePropertyRow(
                  l10n.fileModified,
                  stat.modified.toString().split('.').first,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              style: TextButton.styleFrom(shape: _cleanerButtonShape),
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(l10n.close.toUpperCase()),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.tr.cleanerLoadPropsFailed(e.toString())),
        ),
      );
    }
  }

  Widget _nodePropertyRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }

  /// Show the cleaner-specific context menu for a disk tree node.
  void _showNodeContextMenu(DiskTreeNode node, Offset globalPosition) {
    if (node.fullPath.isEmpty) return;

    final l10n = AppLocalizations.of(context)!;
    final entity = node.isFile ? File(node.fullPath) : Directory(node.fullPath);
    final isDesktopPlatform =
        Platform.isWindows || Platform.isLinux || Platform.isMacOS;
    final isImage = node.isFile && FileTypeUtils.isImageFile(node.fullPath);
    final isVideo = node.isFile && FileTypeUtils.isVideoFile(node.fullPath);
    final canShowShellMenu =
        Platform.isWindows &&
        FileSystemEntity.typeSync(node.fullPath) !=
            FileSystemEntityType.notFound;
    final sections = <ContextMenuSection>[
      ContextMenuSection(
        title: l10n.open,
        actions: [
          if (_aiAvailable)
            ContextMenuAction(
              id: 'ask_cb_agent',
              label: node.isFile
                  ? l10n.askCbAgentAboutThisFile
                  : l10n.askCbAgentAboutThisFolder,
              icon: PhosphorIconsLight.sparkle,
              onSelected: (_) => _askAiAboutNode(node),
            ),
          if (node.isFile && isVideo)
            ContextMenuAction(
              id: 'play_video',
              label: l10n.playVideo,
              icon: PhosphorIconsLight.playCircle,
              onSelected: (_) => ExternalAppHelper.openFileWithApp(
                node.fullPath,
                'shell_open',
              ),
            ),
          if (node.isFile && isImage)
            ContextMenuAction(
              id: 'view_image',
              label: l10n.viewImage,
              icon: PhosphorIconsLight.image,
              onSelected: (_) => ExternalAppHelper.openFileWithApp(
                node.fullPath,
                'shell_open',
              ),
            ),
          if (node.isFile)
            ContextMenuAction(
              id: 'open',
              label: l10n.open,
              icon: PhosphorIconsLight.file,
              onSelected: (_) => ExternalAppHelper.openFileWithApp(
                node.fullPath,
                'shell_open',
              ),
            ),
          if (node.isFile && isDesktopPlatform)
            ContextMenuAction(
              id: 'open_file_location',
              label: context.tr.openFileLocation,
              icon: PhosphorIconsLight.folderOpen,
              onSelected: (_) => EntityOpenActions.openInNewTab(
                context,
                sourcePath: node.fullPath,
                preferredTabName: p.basename(p.dirname(node.fullPath)),
                openContainingFolder: true,
              ),
            ),
          if (isDesktopPlatform)
            ContextMenuAction(
              id: 'open_in_new_tab',
              label: l10n.openInNewTab,
              icon: PhosphorIconsLight.squaresFour,
              onSelected: (_) => EntityOpenActions.openInNewTab(
                context,
                sourcePath: node.fullPath,
              ),
            ),
          if (isDesktopPlatform)
            ContextMenuAction(
              id: 'open_in_new_window',
              label: '${l10n.open} ${l10n.newWindow.toLowerCase()}',
              icon: PhosphorIconsLight.appWindow,
              onSelected: (_) => EntityOpenActions.openInNewWindow(
                context,
                sourcePath: node.fullPath,
              ),
            ),
          if (node.isFile)
            ContextMenuAction(
              id: 'open_with',
              label: l10n.openWith,
              icon: PhosphorIconsLight.arrowSquareOut,
              onSelected: (_) => RouteUtils.showAcrylicDialog(
                context: context,
                builder: (_) => OpenWithDialog(filePath: node.fullPath),
              ),
            ),
          if (node.isFile)
            ContextMenuAction(
              id: 'choose_default_app',
              label: l10n.chooseDefaultApp,
              icon: PhosphorIconsLight.appWindow,
              onSelected: (_) => RouteUtils.showAcrylicDialog(
                context: context,
                builder: (_) => OpenWithDialog(
                  filePath: node.fullPath,
                  saveAsDefaultOnSelect: true,
                ),
              ),
            ),
          ContextMenuAction(
            id: 'refresh_subtree',
            label: l10n.refresh,
            icon: PhosphorIconsLight.arrowsClockwise,
            isEnabled: !_isRefreshingNode,
            onSelected: (_) => _refreshNodeSubtree(node),
          ),
        ],
      ),
      ContextMenuSection(
        title: l10n.copy,
        actions: [
          ContextMenuAction(
            id: 'copy',
            label: l10n.copy,
            icon: PhosphorIconsLight.copy,
            onSelected: (_) => FileOperationsHandler.copyToClipboard(
              context: context,
              entity: entity,
            ),
          ),
          ContextMenuAction(
            id: 'cut',
            isEnabled: !node.isSystemProtected,
            label: l10n.cut,
            icon: PhosphorIconsLight.scissors,
            onSelected: (_) => FileOperationsHandler.cutToClipboard(
              context: context,
              entity: entity,
            ),
          ),
          if (!node.isFile)
            ContextMenuAction(
              id: 'paste',
              label: l10n.pasteHere,
              icon: PhosphorIconsLight.clipboard,
              onSelected: (_) => FileOperationsHandler.pasteFromClipboard(
                context: context,
                destinationPath: node.fullPath,
              ),
            ),
          ContextMenuAction(
            id: 'rename',
            isEnabled: !node.isSystemProtected,
            label: l10n.rename,
            icon: PhosphorIconsLight.pencilSimple,
            onSelected: (_) => FileOperationsHandler.showRenameDialog(
              context: context,
              entity: entity,
            ),
          ),
          ContextMenuAction(
            id: 'tags',
            label: l10n.manageTags,
            icon: PhosphorIconsLight.tag,
            onSelected: (_) =>
                tag_dialogs.showAddTagToFileDialog(context, node.fullPath),
          ),
        ],
      ),
      ContextMenuSection(
        title: l10n.properties,
        actions: [
          ContextMenuAction(
            id: 'properties',
            label: l10n.properties,
            icon: PhosphorIconsLight.info,
            onSelected: (_) => _showNodeProperties(node),
          ),
          if (canShowShellMenu && !node.isSystemProtected)
            ContextMenuAction(
              id: 'more_options',
              label: l10n.moreOptions,
              icon: PhosphorIconsLight.dotsThreeVertical,
              onSelected: (_) => WindowsShellContextMenu.showForPaths(
                paths: [node.fullPath],
                globalPosition: globalPosition,
                devicePixelRatio: MediaQuery.of(context).devicePixelRatio,
              ),
            ),
        ],
      ),
    ];

    showContextMenuPopup(
      context: context,
      globalPosition: globalPosition,
      sections: sections,
    );
  }
}

// =============================================================================
// Tree row widget (recursive, collapsible)
// =============================================================================

class _TreeRow extends StatefulWidget {
  final DiskTreeNode node;
  final int depth;
  final int parentSize;
  final ThemeData theme;
  final ValueChanged<DiskTreeNode> onSelect;
  final void Function(DiskTreeNode, bool?) onToggleJunk;
  final ValueChanged<DiskTreeNode>? onAskAi;
  final void Function(DiskTreeNode, Offset)? onShowContextMenu;
  final bool Function(DiskTreeNode)? nodeFilter;

  const _TreeRow({
    required this.node,
    required this.depth,
    required this.parentSize,
    required this.theme,
    required this.onSelect,
    required this.onToggleJunk,
    this.onAskAi,
    this.onShowContextMenu,
    this.nodeFilter,
  });

  @override
  State<_TreeRow> createState() => _TreeRowState();
}

class _TreeRowState extends State<_TreeRow> {
  bool _isHovering = false;

  int _countJunkNodes(DiskTreeNode node) {
    int count = node.fullPath.isNotEmpty && !node.isSystemProtected ? 1 : 0;
    for (final c in node.children) {
      count += _countJunkNodes(c);
    }
    return count;
  }

  int _countCheckedJunkNodes(DiskTreeNode node) {
    int count = node.fullPath.isNotEmpty && node.isSelectedForDeletion ? 1 : 0;
    for (final c in node.children) {
      count += _countCheckedJunkNodes(c);
    }
    return count;
  }

  bool? _checkboxState(DiskTreeNode node) {
    final total = _countJunkNodes(node);
    if (total == 0) return false;
    final checked = _countCheckedJunkNodes(node);
    if (checked == 0) return false;
    if (checked == total) return true;
    return null; // indeterminate (dash)
  }

  void _applyCheckRecursive(DiskTreeNode node, bool checked) {
    if (node.fullPath.isNotEmpty) {
      node.isSelectedForDeletion = checked && !node.isSystemProtected;
    }
    for (final c in node.children) {
      _applyCheckRecursive(c, checked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final node = widget.node;
    final theme = widget.theme;
    final indent = 16.0 * widget.depth;
    final percent = node.percentOf(widget.parentSize);
    final hasChildren = !node.isFile && node.children.isNotEmpty;
    final isJunk = node.isJunk || node.hasJunkChildren;
    final categoryId = node.junkCategoryId;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MouseRegion(
          onEnter: (_) => setState(() => _isHovering = true),
          onExit: (_) => setState(() => _isHovering = false),
          child: InkWell(
            onTap: () {
              if (hasChildren) {
                setState(() => node.isExpanded = !node.isExpanded);
              }
              widget.onSelect(node);
            },
            onSecondaryTapUp:
                widget.onShowContextMenu == null || node.fullPath.isEmpty
                ? null
                : (d) => widget.onShowContextMenu!(node, d.globalPosition),
            child: Container(
              color: isJunk
                  ? Colors.orange.withValues(alpha: 0.06)
                  : Colors.transparent,
              padding: EdgeInsets.only(
                left: 12 + indent,
                right: 12,
                top: 4,
                bottom: 4,
              ),
              child: Row(
                children: [
                  // Selection checkbox
                  SizedBox(
                    width: 28,
                    child: Checkbox(
                      tristate: true,
                      value: _checkboxState(node),
                      onChanged: node.isSystemProtected
                          ? null
                          : (v) {
                              // Flutter tristate cycles true -> null -> false.
                              // For cleaner UX, clicking a fully checked node
                              // unchecks the whole subtree; clicking partial or
                              // unchecked nodes checks the subtree.
                              final target = _checkboxState(node) != true;
                              setState(() {
                                _applyCheckRecursive(node, target);
                              });
                              widget.onToggleJunk(node, target);
                            },
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                  // Expand arrow
                  SizedBox(
                    width: 20,
                    child: hasChildren
                        ? AnimatedRotation(
                            duration: const Duration(milliseconds: 150),
                            turns: node.isExpanded ? 0.25 : 0.0,
                            child: Icon(
                              PhosphorIconsLight.caretRight,
                              size: 12,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                  // Icon + Name + Junk badge
                  Expanded(
                    flex: 4,
                    child: Row(
                      children: [
                        Icon(
                          node.isFile
                              ? PhosphorIconsLight.file
                              : PhosphorIconsLight.folder,
                          size: 15,
                          color: node.isJunk
                              ? Colors.orange
                              : node.isFile
                              ? theme.colorScheme.onSurfaceVariant
                              : theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            node.name,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: node.isFile
                                  ? FontWeight.normal
                                  : FontWeight.w500,
                              color: node.isJunk
                                  ? Colors.orange.shade800
                                  : theme.colorScheme.onSurface,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        // Junk category badge
                        if (node.isSystemProtected)
                          _CleanerProtectionBadge(node: node),
                        if (categoryId != null && !node.isSystemProtected)
                          CbTooltip(
                            // Answers "why is this junk?" without making the
                            // user open the folder to find out.
                            message: _CbAgentCleanerScreenState._junkReason(
                              AppLocalizations.of(context)!,
                              categoryId,
                            ),
                            child: Container(
                              margin: const EdgeInsets.only(left: 6),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.orange.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(3),
                              ),
                              child: Text(
                                _junkLabel(context, categoryId),
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.orange.shade800,
                                ),
                              ),
                            ),
                          ),
                        // Ask AI button (on hover)
                        if (_isHovering && widget.onAskAi != null)
                          Padding(
                            padding: const EdgeInsets.only(left: 4),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () => widget.onAskAi!(node),
                              child: CbTooltip(
                                message: AppLocalizations.of(
                                  context,
                                )!.diskCleanerAskAgentAboutThis,
                                child: Icon(
                                  PhosphorIconsLight.sparkle,
                                  size: 14,
                                  color: theme.colorScheme.tertiary,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  // Size
                  SizedBox(
                    width: 80,
                    child: Text(
                      _CbAgentCleanerScreenState._fmt(node.sizeBytes),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                      textAlign: TextAlign.right,
                    ),
                  ),
                  const SizedBox(width: 10),
                  // % bar
                  SizedBox(
                    width: 90,
                    child: _PercentBar(percent: percent, isJunk: node.isJunk),
                  ),
                  // File count
                  SizedBox(
                    width: 60,
                    child: Text(
                      node.isFile ? '' : '${node.fileCount}',
                      style: TextStyle(
                        fontSize: 11,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.right,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        // Children (capped at 100 to avoid jank on large folders)
        if (node.isExpanded && hasChildren)
          ..._buildVisibleChildren(node, theme),
      ],
    );
  }

  static const int _maxVisibleChildren = 100;

  List<Widget> _buildVisibleChildren(DiskTreeNode node, ThemeData theme) {
    final filtered = node.children
        .where((child) => widget.nodeFilter?.call(child) ?? true)
        .toList();
    final visible = filtered.take(_maxVisibleChildren);
    final hiddenCount = filtered.length - visible.length;

    final rows = visible
        .map(
          (child) => _TreeRow(
            node: child,
            depth: widget.depth + 1,
            parentSize: node.sizeBytes,
            theme: theme,
            onSelect: widget.onSelect,
            onToggleJunk: widget.onToggleJunk,
            onAskAi: widget.onAskAi,
            onShowContextMenu: widget.onShowContextMenu,
            nodeFilter: widget.nodeFilter,
          ),
        )
        .toList();

    if (hiddenCount > 0) {
      rows.add(
        _TreeRow(
          node: DiskTreeNode(
            name: AppLocalizations.of(
              context,
            )!.diskCleanerAndMoreItems(hiddenCount),
            fullPath: '',
            isFile: true,
            sizeBytes: 0,
          ),
          depth: widget.depth + 1,
          parentSize: node.sizeBytes,
          theme: theme,
          onSelect: (_) {},
          onToggleJunk: (_, _) {},
        ),
      );
    }

    return rows;
  }

  static String _junkLabel(BuildContext context, String categoryId) {
    switch (categoryId) {
      case 'windows_temp':
        return context.tr.jlTemp;
      case 'browser_cache':
        return context.tr.jlBrowser;
      case 'recycle_bin':
        return context.tr.jlRecycle;
      case 'thumbnail_cache':
        return context.tr.jlThumbs;
      case 'app_cache':
        return context.tr.jlAppCache;
      case 'crash_dumps_logs':
        return context.tr.jlCrashLog;
      case 'windows_update_cache':
        return context.tr.jlWinUpdate;
      case 'prefetch':
        return context.tr.jlPrefetch;
      case 'delivery_optimization':
        return context.tr.jlDelivery;
      case 'dev_cache':
        return context.tr.jlDevCache;
      case 'system_cache':
        return context.tr.diskCleanerCategorySystemCache;
      case 'package_download_cache':
        return context.tr.diskCleanerCategoryPackageDownloads;
      case 'electron_cache':
        return context.tr.diskCleanerCategoryElectronCache;
      case 'xcode_build_cache':
        return context.tr.diskCleanerCategoryXcodeBuild;
      case 'xcode_junk':
        return context.tr.diskCleanerCategoryXcodeJunk;
      case 'xcode_simulator_data':
        return context.tr.diskCleanerCategoryXcodeSimulatorData;
      default:
        return CleanerAuditLabels.title(context.tr, categoryId) ??
            context.tr.jlJunk;
    }
  }
}

// =============================================================================
// Percent bar
// =============================================================================

class _PercentBar extends StatelessWidget {
  final double percent;
  final bool isJunk;

  const _PercentBar({required this.percent, this.isJunk = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = isJunk ? Colors.orange : _barColor(percent);
    return Row(
      children: [
        Expanded(
          child: Container(
            height: 12,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(2),
              color: theme.colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.5,
              ),
            ),
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: percent.clamp(0.0, 1.0),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(2),
                  color: color,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 4),
        SizedBox(
          width: 32,
          child: Text(
            '${(percent * 100).toStringAsFixed(0)}%',
            style: const TextStyle(fontSize: 10),
            textAlign: TextAlign.right,
          ),
        ),
      ],
    );
  }

  static Color _barColor(double percent) {
    if (percent > 0.5) return Colors.green.shade600;
    if (percent > 0.25) return Colors.green.shade400;
    if (percent > 0.1) return Colors.lightGreen;
    return Colors.grey.shade400;
  }
}

// =============================================================================
// Pie chart painter
// =============================================================================

class _PieSegment {
  final double value;
  final Color color;
  final String label;
  const _PieSegment({
    required this.value,
    required this.color,
    required this.label,
  });
}

class _PieChartPainter extends CustomPainter {
  final List<_PieSegment> segments;
  final double total;

  /// Slice matching the focused tree row, drawn pulled out and outlined.
  final int? highlightIndex;

  _PieChartPainter({
    required this.segments,
    required this.total,
    this.highlightIndex,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 8;
    double startAngle = -math.pi / 2;

    for (var i = 0; i < segments.length; i++) {
      final seg = segments[i];
      final sweep = total > 0 ? (seg.value / total) * 2 * math.pi : 0.0;
      final isHighlighted = i == highlightIndex;

      // Offset the focused slice along its own mid-angle so the link to the
      // tree selection is readable at a glance.
      var sliceCenter = center;
      if (isHighlighted && sweep > 0) {
        final midAngle = startAngle + sweep / 2;
        sliceCenter =
            center + Offset(math.cos(midAngle), math.sin(midAngle)) * 6;
      }
      final rect = Rect.fromCircle(center: sliceCenter, radius: radius);

      final paint = Paint()
        ..color = seg.color
        ..style = PaintingStyle.fill;
      canvas.drawArc(rect, startAngle, sweep, true, paint);

      // Thin white separator
      final sepPaint = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = isHighlighted ? 2.5 : 1.5;
      canvas.drawArc(rect, startAngle, sweep, true, sepPaint);

      startAngle += sweep;
    }
  }

  @override
  bool shouldRepaint(_PieChartPainter old) {
    if (old.total != total ||
        old.segments.length != segments.length ||
        old.highlightIndex != highlightIndex) {
      return true;
    }
    for (var i = 0; i < segments.length; i++) {
      final a = segments[i];
      final b = old.segments[i];
      if (a.value != b.value || a.color != b.color || a.label != b.label) {
        return true;
      }
    }
    return false;
  }
}

// =============================================================================
// Scan ring painter (reused from before)
// =============================================================================

// =============================================================================
// Flat tree row model + widget for ListView.builder
// =============================================================================

class _CleanerProtectionBadge extends StatelessWidget {
  final DiskTreeNode node;

  const _CleanerProtectionBadge({required this.node});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return CbTooltip(
      message: l.diskCleanerProtectedReason,
      child: Semantics(
        label:
            '${l.diskCleanerProtectedLabel}. ${l.diskCleanerProtectedReason}',
        child: Container(
          key: ValueKey('cleaner-protected-${node.fullPath}'),
          margin: const EdgeInsets.only(left: 6),
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.09),
            borderRadius: BorderRadius.circular(3),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(PhosphorIconsLight.lockSimple, size: 11, color: color),
              const SizedBox(width: 3),
              Text(
                l.diskCleanerProtectedLabel,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FlatRow {
  final DiskTreeNode node;
  final int depth;
  final int parentSize;
  final _FlatRow? parent;
  const _FlatRow({
    required this.node,
    required this.depth,
    required this.parentSize,
    this.parent,
  });

  /// Whether a folder above this row is selected, which already includes it.
  bool isInsideSelection(Set<String> selectedPaths) {
    for (var row = parent; row != null; row = row.parent) {
      if (selectedPaths.contains(row.node.fullPath)) return true;
    }
    return false;
  }
}

class _FlatTreeRowWidget extends StatefulWidget {
  final _FlatRow row;
  final ThemeData theme;
  final CleanerFolderGrowth? growth;
  final ValueListenable<Set<String>> selectedPaths;
  final ValueListenable<String?> focusedPath;
  final CleanerItemAnalysis? agentAnalysis;
  final bool agentInspecting;
  final VoidCallback onTap;
  final VoidCallback? onExpandToggle;
  final VoidCallback? onAskAi;
  final void Function(DiskTreeNode, Offset)? onShowContextMenu;

  const _FlatTreeRowWidget({
    required this.row,
    required this.theme,
    required this.growth,
    required this.selectedPaths,
    required this.focusedPath,
    this.agentAnalysis,
    this.agentInspecting = false,
    required this.onTap,
    this.onExpandToggle,
    this.onAskAi,
    this.onShowContextMenu,
  });

  @override
  State<_FlatTreeRowWidget> createState() => _FlatTreeRowWidgetState();
}

class _FlatTreeRowWidgetState extends State<_FlatTreeRowWidget> {
  bool _hovering = false;
  String? _lastTapPath;
  DateTime? _lastTapAt;

  void _handleTap(bool hasChildren) {
    final path = widget.row.node.fullPath;
    final now = DateTime.now();
    final lastTapAt = _lastTapAt;
    final isDoubleTap =
        _lastTapPath == path &&
        lastTapAt != null &&
        now.difference(lastTapAt) <= const Duration(milliseconds: 300);

    if (isDoubleTap) {
      widget.onTap();
      final onExpandToggle = widget.onExpandToggle;
      if (hasChildren && onExpandToggle != null) {
        onExpandToggle();
      }
      _lastTapPath = null;
      _lastTapAt = null;
      return;
    }

    _lastTapPath = path;
    _lastTapAt = now;
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final node = widget.row.node;
    final indent = 16.0 * widget.row.depth;
    final percent = node.percentOf(widget.row.parentSize);
    final hasChildren = !node.isFile && node.children.isNotEmpty;
    final isJunk = node.isJunk || node.hasJunkChildren;
    final categoryId = node.junkCategoryId;
    final growth = widget.growth;
    final theme = widget.theme;
    final localizations = AppLocalizations.of(context)!;

    return ValueListenableBuilder<Set<String>>(
      valueListenable: widget.selectedPaths,
      builder: (context, selectedPaths, _) {
        final isSelected = selectedPaths.contains(node.fullPath);
        // Only the folder itself is a target, but its rows go with it: a
        // lighter tint shows that without looking like a target of its own.
        final isCovered =
            !isSelected && widget.row.isInsideSelection(selectedPaths);
        return ValueListenableBuilder<String?>(
          valueListenable: widget.focusedPath,
          builder: (context, focusedPath, _) => MouseRegion(
            onEnter: (_) => setState(() => _hovering = true),
            onExit: (_) => setState(() => _hovering = false),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _handleTap(hasChildren),
              onSecondaryTapUp:
                  widget.onShowContextMenu == null || node.fullPath.isEmpty
                  ? null
                  : (d) => widget.onShowContextMenu!(node, d.globalPosition),
              child: AnimatedContainer(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 180),
                key: ValueKey<String>(
                  'cleaner-tree-row-${isSelected ? 'selected' : 'idle'}-${node.fullPath}',
                ),
                decoration: BoxDecoration(
                  border: Border(
                    left: BorderSide(
                      color: widget.agentInspecting
                          ? theme.colorScheme.primary
                          : Colors.transparent,
                      width: 3,
                    ),
                  ),
                  color: isSelected
                      ? theme.colorScheme.primary.withValues(alpha: 0.14)
                      : isCovered
                      ? theme.colorScheme.primary.withValues(alpha: 0.09)
                      : focusedPath == node.fullPath
                      ? theme.colorScheme.primary.withValues(alpha: 0.06)
                      : _hovering
                      ? theme.colorScheme.primary.withValues(alpha: 0.06)
                      : isJunk
                      ? Colors.orange.withValues(alpha: 0.04)
                      : growth != null
                      ? Colors.green.withValues(alpha: 0.06)
                      : Colors.transparent,
                ),
                padding: EdgeInsets.only(left: 12 + indent, right: 12),
                child: Row(
                  children: [
                    SizedBox(
                      width: 20,
                      child: hasChildren
                          ? GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: widget.onExpandToggle,
                              child: Icon(
                                node.isExpanded
                                    ? PhosphorIconsLight.caretDown
                                    : PhosphorIconsLight.caretRight,
                                size: 12,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                    Expanded(
                      flex: 4,
                      child: Row(
                        children: [
                          Icon(
                            node.isFile
                                ? PhosphorIconsLight.file
                                : PhosphorIconsLight.folder,
                            size: 14,
                            color: node.isJunk
                                ? Colors.orange
                                : node.isFile
                                ? theme.colorScheme.onSurfaceVariant
                                : theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              _CbAgentCleanerScreenState._displayName(
                                localizations,
                                node,
                              ),
                              style: TextStyle(
                                fontSize: 12,
                                fontStyle: node.isAggregate
                                    ? FontStyle.italic
                                    : FontStyle.normal,
                                fontWeight: node.isFile
                                    ? FontWeight.normal
                                    : FontWeight.w500,
                                color: node.isAggregate
                                    ? theme.colorScheme.onSurfaceVariant
                                    : node.isJunk
                                    ? Colors.orange.shade800
                                    : theme.colorScheme.onSurface,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (widget.agentInspecting)
                            Tooltip(
                              message: localizations.diskCleanerAgentInspecting,
                              child: Icon(
                                PhosphorIconsLight.sparkle,
                                size: 14,
                                color: theme.colorScheme.primary,
                              ),
                            ),
                          if (node.isSystemProtected)
                            _CleanerProtectionBadge(node: node),
                          if (!node.isSystemProtected &&
                              widget.agentAnalysis != null) ...[
                            const SizedBox(width: 6),
                            CleanerDecisionBadge(
                              analysis: widget.agentAnalysis!,
                            ),
                          ],
                          if (categoryId != null && !node.isSystemProtected)
                            CbTooltip(
                              // Answers "why is this junk?" without making the
                              // user open the folder to find out.
                              message: _CbAgentCleanerScreenState._junkReason(
                                localizations,
                                categoryId,
                              ),
                              child: Container(
                                margin: const EdgeInsets.only(left: 4),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.orange.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(3),
                                ),
                                child: Text(
                                  _junkLabel(context, categoryId),
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.orange.shade800,
                                  ),
                                ),
                              ),
                            ),
                          if (growth != null)
                            CbTooltip(
                              message:
                                  '${growth.path}\n${localizations.diskCleanerGrowthCurrentSize(_CbAgentCleanerScreenState._fmt(growth.currentSizeBytes))}',
                              child: Container(
                                key: ValueKey<String>(
                                  'cleaner-growth-badge-${node.fullPath}',
                                ),
                                margin: const EdgeInsets.only(left: 4),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.green.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(3),
                                ),
                                child: Text(
                                  localizations.diskCleanerGrowthIncrease(
                                    _CbAgentCleanerScreenState._fmt(
                                      growth.increasedBytes,
                                    ),
                                  ),
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.green.shade700,
                                  ),
                                ),
                              ),
                            ),
                          if (widget.onAskAi != null && _hovering)
                            Padding(
                              padding: const EdgeInsets.only(left: 4),
                              child: GestureDetector(
                                onTap: widget.onAskAi,
                                child: Icon(
                                  PhosphorIconsLight.sparkle,
                                  size: 12,
                                  color: theme.colorScheme.tertiary,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    SizedBox(
                      width: 80,
                      child: Text(
                        _CbAgentCleanerScreenState._fmt(node.sizeBytes),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                        textAlign: TextAlign.right,
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 90,
                      child: _PercentBar(percent: percent, isJunk: node.isJunk),
                    ),
                    SizedBox(
                      width: 60,
                      child: Text(
                        node.isFile ? '' : '${node.fileCount}',
                        style: TextStyle(
                          fontSize: 11,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        textAlign: TextAlign.right,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  static String _junkLabel(BuildContext context, String categoryId) {
    switch (categoryId) {
      case 'windows_temp':
        return context.tr.jlTemp;
      case 'browser_cache':
        return context.tr.jlBrowser;
      case 'recycle_bin':
        return context.tr.jlRecycle;
      case 'thumbnail_cache':
        return context.tr.jlThumbs;
      case 'app_cache':
        return context.tr.jlAppCache;
      case 'crash_dumps_logs':
        return context.tr.jlCrashLog;
      case 'windows_update_cache':
        return context.tr.jlWinUpdate;
      case 'prefetch':
        return context.tr.jlPrefetch;
      case 'delivery_optimization':
        return context.tr.jlDelivery;
      case 'dev_cache':
        return context.tr.jlDevCache;
      case 'system_cache':
        return context.tr.diskCleanerCategorySystemCache;
      case 'package_download_cache':
        return context.tr.diskCleanerCategoryPackageDownloads;
      case 'electron_cache':
        return context.tr.diskCleanerCategoryElectronCache;
      case 'xcode_build_cache':
        return context.tr.diskCleanerCategoryXcodeBuild;
      case 'xcode_junk':
        return context.tr.diskCleanerCategoryXcodeJunk;
      case 'xcode_simulator_data':
        return context.tr.diskCleanerCategoryXcodeSimulatorData;
      default:
        return CleanerAuditLabels.title(context.tr, categoryId) ??
            context.tr.jlJunk;
    }
  }
}

/// Hot progress snapshot for the cleanup phase. Lives behind a
/// [ValueNotifier] so the disk tree and pie chart do not rebuild on every
/// progress tick.
class _CleanProgressSnapshot {
  final int done;
  final int total;

  /// Bytes removed out of the bytes sent to delete calls; 0/0 when the
  /// cleanup does not weigh progress by size.
  final int doneBytes;
  final int totalBytes;

  /// The service's own overall fraction, which also covers the folder the
  /// Recycle Bin is working on; see [DiskCleanerService.cleanJunk].
  final double? shellFraction;

  /// Files the Recycle Bin has counted in the running batch, zero otherwise.
  final int counted;

  /// Everything is deleted and the scan results are being updated.
  final bool isFinishing;
  final String currentPath;
  final String status;

  const _CleanProgressSnapshot({
    this.done = 0,
    this.total = 0,
    this.doneBytes = 0,
    this.totalBytes = 0,
    this.shellFraction,
    this.counted = 0,
    this.isFinishing = false,
    this.currentPath = '',
    this.status = '',
  });

  /// Size-weighted when sizes are known, so one large folder moves the bar
  /// while it is deleted; otherwise by target count. Null while preparing
  /// and finishing.
  double? get fraction {
    if (total == 0 || isFinishing) return null;
    final shell = shellFraction;
    if (shell != null) return shell.clamp(0.0, 1.0);
    if (totalBytes > 0) return (doneBytes / totalBytes).clamp(0.0, 1.0);
    return (done / total).clamp(0.0, 1.0);
  }
}
