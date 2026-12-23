import 'package:cb_file_manager/helpers/core/text_utils.dart';
import 'package:cb_file_manager/ui/components/common/search_text_field.dart';
import 'dart:io';
import 'dart:async'; // Add this import for Completer
// For math operations with drag selection and min/max functions

import '../../components/common/shared_action_bar.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:cb_file_manager/design_system/cb_design_system.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:cb_file_manager/helpers/core/user_preferences.dart';
// Import for keyboard keys
import 'package:cb_file_manager/ui/tab_manager/core/tab_manager.dart';
import 'package:cb_file_manager/ui/utils/app_busy_cursor.dart';
import 'package:cb_file_manager/ui/utils/fluent_background.dart'; // Import the Fluent Design background

// Import network browsing components
import 'package:cb_file_manager/bloc/network_browsing/network_browsing_bloc.dart';
import 'package:cb_file_manager/bloc/network_browsing/network_browsing_event.dart';
import 'package:cb_file_manager/bloc/network_browsing/network_browsing_state.dart';

// Import folder list state for models
import '../folder_list/folder_list_state.dart';
import '../folder_list/components/index.dart' as folder_list_components;

// Import selection bloc
import 'package:cb_file_manager/bloc/selection/selection.dart';

// Import tab manager components
import 'components/network_recovery_view.dart';
import 'components/network_navigation_bar.dart';
import '../../components/common/screen_scaffold.dart';
import 'package:cb_file_manager/ui/tab_manager/core/tab_data.dart'; // Import TabData explicitly

// Add imports for hardware acceleration
import 'package:cb_file_manager/config/languages/app_localizations.dart';
import 'package:cb_file_manager/ui/widgets/tree_view/tree_view.dart';

import 'package:path/path.dart' as p;
import 'package:cb_file_manager/helpers/network/network_thumbnail_helper.dart';
import 'package:cb_file_manager/ui/widgets/thumbnail_loader.dart';
import 'package:cb_file_manager/ui/utils/file_type_utils.dart';
import 'package:cb_file_manager/ui/components/common/skeleton_helper.dart';
import 'package:cb_file_manager/helpers/network/streaming_helper.dart';
import 'package:cb_file_manager/ui/utils/platform_utils.dart';
import 'package:cb_file_manager/ui/widgets/drag_selection_region.dart';
import 'package:cb_file_manager/ui/widgets/selection_geometry_item.dart';
import 'package:cb_file_manager/ui/tab_manager/core/tabbed_folder/tabbed_folder_drag_selection_controller.dart';
import 'package:cb_file_manager/services/network_browsing/sftp_service.dart';
import 'package:cb_file_manager/services/network_browsing/ftp_service.dart';
import 'package:cb_file_manager/services/network_browsing/remote_edit_session.dart';
import 'package:cb_file_manager/services/ssh/sftp_transfer.dart';
import 'components/remote_edit_coordinator.dart';
import 'components/remote_edit_strings.dart';
import '../ssh/sftp_browser_actions.dart';
import '../ssh/sftp_name_dialog.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:cb_file_manager/helpers/files/directory_picker.dart';
import '../../utils/route.dart';
import '../../components/common/shared_file_context_menu.dart';
import '../../components/common/app_toast.dart';
import '../../../config/translation_helper.dart';
import 'package:cb_file_manager/ui/tab_manager/mobile/mobile_file_actions_controller.dart';
import 'package:cb_file_manager/ui/utils/grid_zoom_constraints.dart';
import 'package:cb_file_manager/ui/utils/view_mode_spectrum.dart';
import 'package:cb_file_manager/ui/widgets/selection_summary_tooltip.dart';
import 'package:cb_file_manager/ui/components/common/file_view_shell.dart';
import '../../components/common/file_keyboard_shortcuts.dart';
import '../../components/common/optimized_interaction_handler.dart';
import '../../tab_manager/core/tab_focus_gate.dart';
import 'package:cb_file_manager/ui/components/common/browser_like_collection_view.dart';

/// A screen for browsing network locations, with a UI consistent with TabbedFolderListScreen
class NetworkBrowserScreen extends StatefulWidget {
  final String path;
  final String tabId;
  final bool showAppBar;

  const NetworkBrowserScreen({
    super.key,
    required this.path,
    required this.tabId,
    this.showAppBar = true,
  });

  @override
  State<NetworkBrowserScreen> createState() => _NetworkBrowserScreenState();
}

class _NetworkBrowserScreenState extends State<NetworkBrowserScreen>
    with SingleTickerProviderStateMixin {
  static const _viewModes = {
    ViewMode.tree,
    ViewMode.details,
    ViewMode.list,
    ViewMode.grid,
  };
  static const bool _enableVerboseLogs = false;
  late SearchTextController _searchController;
  final _searchFocusNode = FocusNode(debugLabel: 'network search');

  late SelectionBloc _selectionBloc;
  bool _showSearchBar = false;
  String _currentPath = '';
  final ScrollController _scrollController = ScrollController();

  // View and sort preferences
  ViewMode _viewMode = ViewMode.list;
  SortOption _sortOption = SortOption.nameAsc;
  int _gridZoomLevel = 3;
  Future<void> _zoomWrites = Future.value();
  bool _presentationChanged = false;
  ColumnVisibility _columnVisibility = const ColumnVisibility();
  bool _arePreferencesLoading = true;

  // Network browsing BLoC
  late NetworkBrowsingBloc _networkBrowsingBloc;

  // Flag to track if we're handling a path update to avoid duplicate loads
  bool _isHandlingPathUpdate = false;

  // Flag to prevent multiple loads
  bool _isLoadingStarted = false;

  // Flag to track if there are background thumbnail tasks
  bool _hasPendingThumbnails = false;

  // Flag to force immediate UI transition when navigating to a new path.
  // This prevents the old directory contents from being displayed while the next
  // directory load is being queued/started (common with slow SMB listings).
  bool _isNavigationPending = false;

  bool _isNetworkLoadScheduled = false;

  // Subscription for thumbnail loading events
  StreamSubscription? _thumbnailLoadingSubscription;
  StreamSubscription? _networkBrowsingSubscription;

  late final TabbedFolderDragSelectionController _dragSelection;
  final GlobalKey _contentStackKey = GlobalKey();
  SftpBrowserActions? _sftpActions;
  SftpFileAccess? _sftpService;
  bool _wasWorking = false;

  /// A notifier, not state: desktop_drop reports the exit synchronously
  /// while this screen rebuilds when its tab is hidden mid-drag.
  final _osDropHover = ValueNotifier(false);
  Widget? _cachedContentView;
  Object? _cachedContentKey;
  final Map<List<FileSystemEntity>, List<FileSystemEntity>> _matchingCache =
      Map.identity();
  String? _matchingQuery;

  void _syncSftpActions(NetworkBrowsingState state) {
    final service = state.currentService;
    final access = service is SftpFileAccess ? service as SftpFileAccess : null;
    final fs = service?.isConnected == true ? access?.transferFileSystem : null;
    if (identical(fs, _sftpActions?.fs)) return;
    _sftpActions?.dispose();
    _sftpService = access;
    _sftpActions = fs == null ? null : SftpBrowserActions(fs);
    _sftpActions?.addListener(_sftpChanged);
    _wasWorking = false;
  }

  void _sftpChanged() {
    _cachedContentView = null;
    if (!mounted) return;
    final working = _sftpActions?.busy ?? false;
    final completed = _wasWorking && !working;
    _wasWorking = working;
    setState(() {});
    if (completed) {
      _clearSelection();
      _refreshFileList();
    }
  }

  Future<void> _withSftpSelection(
    FutureOr<void> Function(SftpBrowserActions, List<TransferEntry>) action, {
    List<String>? paths,
  }) async {
    final actions = _sftpActions;
    final service = _sftpService;
    final selected = paths ?? _selectionBloc.state.allSelectedPaths;
    if (actions == null ||
        service == null ||
        actions.busy ||
        selected.isEmpty) {
      return;
    }
    try {
      final remotePaths = selected.map(service.resolveRemotePath).toSet();
      // Read authoritative metadata, including link flags, before a recursive
      // operation. A directory link must never delete its target's contents.
      final entries = <TransferEntry>[];
      for (final parent in remotePaths.map(actions.fs.paths.dirname).toSet()) {
        entries.addAll(
          (await actions.fs.list(
            parent,
          )).where((e) => remotePaths.contains(e.path)),
        );
      }
      if (!mounted || actions != _sftpActions || actions.busy) {
        return;
      }
      // Selecting a parent and its child in tree view must operate only once.
      final roots = entries
          .where(
            (e) => !entries.any(
              (other) =>
                  other.isDirectory &&
                  other.path != e.path &&
                  actions.fs.paths.isWithin(other.path, e.path),
            ),
          )
          .toList();
      await action(actions, roots);
    } catch (error) {
      if (mounted) AppToast.error(context, error.toString());
    }
  }

  bool get _isDesktopMode => !Platform.isAndroid && !Platform.isIOS;

  @override
  void initState() {
    super.initState();
    _currentPath = widget.path;
    _searchController = SearchTextController();

    // Enable hardware acceleration for smoother animations
    // ignore: deprecated_member_use
    WidgetsBinding.instance.renderView.automaticSystemUiAdjustment = false;
    // Avoid forcing semantics to prevent potential render/semantics assertions

    // Initialize the blocs
    // Directory state belongs to this browser. Physical connections remain
    // shared through NetworkServiceRegistry, but errors/results cannot leak
    // into another tab or the connection manager.
    _networkBrowsingBloc = context
        .read<NetworkBrowsingBloc>()
        .createBrowserSession();
    _selectionBloc = SelectionBloc();
    _dragSelection = TabbedFolderDragSelectionController(
      selectionBloc: _selectionBloc,
      folderPaths: () =>
          _networkBrowsingBloc.state.directories?.map((d) => d.path) ??
          const [],
    );

    // Listen for thumbnail loading changes
    _thumbnailLoadingSubscription = ThumbnailLoader.onPendingTasksChanged
        .listen((count) {
          final hasBackgroundTasks = count > 0;
          if (_hasPendingThumbnails != hasBackgroundTasks) {
            setState(() {
              _hasPendingThumbnails = hasBackgroundTasks;
            });

            // Only show tab loading when there are actual thumbnail tasks
            final isLoading = _hasPendingThumbnails;
            if (mounted) {
              context.read<TabManagerBloc>().add(
                UpdateTabLoading(widget.tabId, isLoading),
              );
            }
          }
        });

    // Load preferences
    _loadPreferences();

    // Listen for network browsing state changes to initialize StreamingHelper
    _networkBrowsingSubscription = _networkBrowsingBloc.stream.listen((state) {
      _syncSftpActions(state);
      if (state.currentService != null && mounted) {
        StreamingHelper.instance.initializeStreaming(state.currentService!);
        debugPrint(
          "NetworkBrowserScreen: StreamingHelper initialized with ${state.currentService!.serviceName}",
        );
      }
    });

    // Load initial directory
    // Add a post-frame callback to ensure the BLoC provider is ready
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_isLoadingStarted) {
        _loadNetworkDirectory();
      }
    });

    // Add listener to search controller to update UI when text changes
    _searchController.addQueryListener(() {
      if (mounted) {
        setState(() {
          // Render the current query against the latest network state.
          _dragSelection.clearItemPositions();
          _clearSelection();
        });
      }
    });

    // Register mobile file actions controller for mobile UI
    // Defer registration until after first frame to ensure context is ready
    if (!isDesktopPlatform) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _registerMobileActionsController();
        }
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    // Set up a listener for TabManagerBloc state changes
    final tabBloc = BlocProvider.of<TabManagerBloc>(context);
    final activeTab = tabBloc.state.activeTab;
    if (activeTab != null &&
        activeTab.id == widget.tabId &&
        activeTab.path != _currentPath) {
      _updatePath(activeTab.path);
    }
  }

  @override
  void didUpdateWidget(NetworkBrowserScreen oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.path != oldWidget.path && widget.path != _currentPath) {
      _updatePath(widget.path);
    }
  }

  @override
  void dispose() {
    // Clean up resources
    _osDropHover.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    _scrollController.dispose();
    _selectionBloc.close();

    _dragSelection.dispose();
    _sftpActions?.dispose();
    _thumbnailLoadingSubscription?.cancel();
    _networkBrowsingSubscription?.cancel();
    _networkBrowsingBloc.close();

    // Remove mobile actions controller
    if (!isDesktopPlatform) {
      MobileFileActionsController.removeTab(widget.tabId);
    }

    // Restore default settings
    // ignore: deprecated_member_use
    WidgetsBinding.instance.renderView.automaticSystemUiAdjustment = true;

    super.dispose();
  }

  /// Register mobile actions controller to connect mobile action buttons with this screen
  void _registerMobileActionsController() {
    if (!mounted) return;

    final controller = MobileFileActionsController.forTab(widget.tabId);

    // Register callbacks (avoid capturing context directly)
    controller.onSearchPressed = () {
      if (mounted) _showSearchTip(context);
    };

    controller.onSortOptionSelected = (option) {
      if (!mounted) return;
      if (_sortOption == option) return; // No change needed

      setState(() {
        _sortOption = option;
      });
      _saveSortSetting(option);

      // Update mobile controller
      controller.currentSortOption = option;

      debugPrint('NetworkBrowserScreen: Sort option changed to $option');

      // Refresh to apply new sort order
      _refreshFileList();
    };

    controller.onViewModeToggled = (mode) {
      if (!mounted) return;
      _setViewMode(mode);
    };

    controller.onRefresh = () {
      if (mounted) _refreshFileList();
    };

    controller.onGridSizePressed = () {
      if (!mounted) return;
      SharedActionBar.showGridSizeDialog(
        context,
        currentGridSize: _gridZoomLevel,
        onApply: _handleGridZoomChange,
        sizeMode: GridSizeMode.columns,
      );
    };

    controller.onSelectionModeToggled = () {
      if (mounted) _toggleSelectionMode();
    };

    // Set initial state
    controller.currentSortOption = _sortOption;
    controller.currentViewMode = _viewMode;
    controller.currentGridSize = _gridZoomLevel;
    controller.currentPath = _currentPath;

    debugPrint(
      'NetworkBrowserScreen: Mobile actions controller registered for tab ${widget.tabId}',
    );
  }

  // Helper methods
  Future<void> _loadPreferences() async {
    try {
      final UserPreferences prefs = UserPreferences.instance;
      await prefs.init();

      final globalViewMode = await prefs.getViewMode();
      final viewMode = await prefs.getNetworkBrowserViewMode(
        fallback: globalViewMode,
      );
      final effectiveViewMode = viewMode == ViewMode.gridPreview
          ? ViewMode.grid
          : _viewModes.contains(viewMode)
          ? viewMode
          : ViewMode.list;
      final globalSortOption = await prefs.getSortOption();
      final sortOption = await prefs.getNetworkBrowserSortOption(
        fallback: globalSortOption,
      );
      final gridZoomLevel = await prefs.getGridZoomLevel();
      final columnVisibility = await prefs.getColumnVisibility();
      final maxZoom = GridZoomConstraints.maxGridSizeForContext(
        // ignore: use_build_context_synchronously
        context,
        mode: GridSizeMode.columns,
      );

      if (mounted) {
        setState(() {
          if (!_presentationChanged) _viewMode = effectiveViewMode;
          _sortOption = sortOption;
          if (!_presentationChanged) {
            _gridZoomLevel = gridZoomLevel.clamp(
              UserPreferences.minGridZoomLevel,
              maxZoom,
            );
          }
          _columnVisibility = columnVisibility;
          _arePreferencesLoading = false;
        });
      }
    } catch (e) {
      // Reduced debug logging
      if (mounted) {
        setState(() {
          _arePreferencesLoading = false;
        });
      }
    }
  }

  Future<void> _saveViewModeSetting(ViewMode mode) async {
    try {
      final UserPreferences prefs = UserPreferences.instance;
      await prefs.init();
      await prefs.setNetworkBrowserViewMode(mode);
    } catch (e) {
      // Reduced debug logging
    }
  }

  Future<void> _saveSortSetting(SortOption option) async {
    try {
      final UserPreferences prefs = UserPreferences.instance;
      await prefs.init();
      await prefs.setNetworkBrowserSortOption(option);
    } catch (e) {
      // Reduced debug logging
    }
  }

  Future<void> _saveGridZoomSetting(int zoomLevel) async {
    _presentationChanged = true;
    if (!mounted) return;
    setState(() => _gridZoomLevel = zoomLevel);
    if (!isDesktopPlatform) {
      MobileFileActionsController.forTab(widget.tabId).currentGridSize =
          zoomLevel;
    }
    try {
      _zoomWrites = _zoomWrites.then(
        (_) async {
          final prefs = UserPreferences.instance;
          await prefs.init();
          await prefs.setGridZoomLevel(zoomLevel);
        },
        onError: (Object _) async {
          await UserPreferences.instance.setGridZoomLevel(zoomLevel);
        },
      );
      await _zoomWrites;
    } catch (e) {
      // Reduced debug logging
    }
  }

  void _toggleSelectionMode({bool? forceValue}) {
    _selectionBloc.add(ToggleSelectionMode(forceValue: forceValue));
  }

  List<FileSystemEntity> _matchingEntities(List<FileSystemEntity>? entities) {
    final query = _searchController.text.trim();
    if (entities == null) return const [];
    if (query.isEmpty) return entities;
    if (_matchingQuery != query || _matchingCache.length > 4) {
      _matchingCache.clear();
    }
    _matchingQuery = query;
    return _matchingCache.putIfAbsent(
      entities,
      () => entities
          .where(
            (entity) => TextUtils.matchesVietnamese(
              entity.path.replaceAll('\\', '/').split('/').last,
              query,
            ),
          )
          .toList(),
    );
  }

  List<String> _visiblePathsForState(NetworkBrowsingState state) {
    final folders = _matchingEntities(
      state.directories,
    ).map((entity) => entity.path);
    final files = _matchingEntities(state.files).map((entity) => entity.path);
    return [...folders, ...files];
  }

  Set<String> _folderPathSetForState(NetworkBrowsingState state) {
    return _matchingEntities(
      state.directories,
    ).map((entity) => entity.path).toSet();
  }

  void _toggleFileSelection(
    String filePath, {
    bool shiftSelect = false,
    bool ctrlSelect = false,
  }) {
    if (!shiftSelect) {
      _selectionBloc.add(
        ToggleFileSelection(
          filePath,
          shiftSelect: false,
          ctrlSelect: ctrlSelect,
        ),
      );
      return;
    }

    final browsingState = _networkBrowsingBloc.state;
    final selectionState = _selectionBloc.state;
    if (selectionState.lastSelectedPath == null) {
      _selectionBloc.add(
        ToggleFileSelection(
          filePath,
          shiftSelect: false,
          ctrlSelect: ctrlSelect,
        ),
      );
      return;
    }

    final visiblePaths = _visiblePathsForState(browsingState);
    final folderPaths = _folderPathSetForState(browsingState);
    final currentIndex = visiblePaths.indexOf(filePath);
    final lastIndex = visiblePaths.indexOf(selectionState.lastSelectedPath!);
    if (currentIndex == -1 || lastIndex == -1) return;

    final start = currentIndex < lastIndex ? currentIndex : lastIndex;
    final end = currentIndex < lastIndex ? lastIndex : currentIndex;
    final range = visiblePaths.sublist(start, end + 1);
    _selectionBloc.add(
      SelectItemsInRect(
        folderPaths: range.where(folderPaths.contains).toSet(),
        filePaths: range.where((path) => !folderPaths.contains(path)).toSet(),
        isCtrlPressed: ctrlSelect,
        isShiftPressed: true,
        lastSelectedPath: filePath,
      ),
    );
  }

  void _toggleFolderSelection(
    String folderPath, {
    bool shiftSelect = false,
    bool ctrlSelect = false,
  }) {
    if (!shiftSelect) {
      _selectionBloc.add(
        ToggleFolderSelection(
          folderPath,
          shiftSelect: false,
          ctrlSelect: ctrlSelect,
        ),
      );
      return;
    }

    final browsingState = _networkBrowsingBloc.state;
    final selectionState = _selectionBloc.state;
    if (selectionState.lastSelectedPath == null) {
      _selectionBloc.add(
        ToggleFolderSelection(
          folderPath,
          shiftSelect: false,
          ctrlSelect: ctrlSelect,
        ),
      );
      return;
    }

    final visiblePaths = _visiblePathsForState(browsingState);
    final folderPaths = _folderPathSetForState(browsingState);
    final currentIndex = visiblePaths.indexOf(folderPath);
    final lastIndex = visiblePaths.indexOf(selectionState.lastSelectedPath!);
    if (currentIndex == -1 || lastIndex == -1) return;

    final start = currentIndex < lastIndex ? currentIndex : lastIndex;
    final end = currentIndex < lastIndex ? lastIndex : currentIndex;
    final range = visiblePaths.sublist(start, end + 1);
    _selectionBloc.add(
      SelectItemsInRect(
        folderPaths: range.where(folderPaths.contains).toSet(),
        filePaths: range.where((path) => !folderPaths.contains(path)).toSet(),
        isCtrlPressed: ctrlSelect,
        isShiftPressed: true,
        lastSelectedPath: folderPath,
      ),
    );
  }

  void _clearSelection() {
    _selectionBloc.add(ClearSelection());
  }

  void _selectAll(NetworkBrowsingState state) {
    _selectionBloc.add(
      SelectAll(
        allFilePaths: _matchingEntities(
          state.files,
        ).whereType<File>().map((file) => file.path).toList(),
        allFolderPaths: _matchingEntities(
          state.directories,
        ).whereType<Directory>().map((directory) => directory.path).toList(),
      ),
    );
  }

  void _toggleViewMode() {
    _presentationChanged = true;
    setState(() {
      if (_viewMode == ViewMode.list) {
        _viewMode = ViewMode.grid;
      } else if (_viewMode == ViewMode.grid) {
        _viewMode = ViewMode.details;
      } else if (_viewMode == ViewMode.details) {
        _viewMode = ViewMode.tree;
      } else {
        _viewMode = ViewMode.list;
      }
    });
    _saveViewModeSetting(_viewMode);

    // Update mobile controller
    if (!isDesktopPlatform) {
      MobileFileActionsController.forTab(widget.tabId).currentViewMode =
          _viewMode;
    }
  }

  void _setViewMode(ViewMode mode) {
    mode = _viewModes.contains(mode) ? mode : ViewMode.list;
    _presentationChanged = true;
    if (_viewMode == mode) return; // No change needed

    setState(() {
      _viewMode = mode;
    });
    _saveViewModeSetting(_viewMode);

    // Update mobile controller
    if (!isDesktopPlatform) {
      MobileFileActionsController.forTab(widget.tabId).currentViewMode =
          _viewMode;
    }

    debugPrint('NetworkBrowserScreen: View mode changed to $_viewMode');
  }

  /// Copies local files and folders into the open remote folder.
  Future<void> _uploadHere(List<String> localPaths) async {
    final actions = _sftpActions;
    final service = _sftpService;
    if (actions == null || service == null || localPaths.isEmpty) return;
    await actions.upload(
      context,
      localPaths,
      service.resolveRemotePath(_currentPath),
    );
  }

  Future<void> _pickAndUpload() async {
    if (_sftpActions == null || _sftpActions!.busy) return;
    final files = await FilePicker.pickFiles(
      dialogTitle: context.tr.sshUploadToServer,
      windowsOptions: const WindowsOptions(lockParentWindow: true),
    );
    if (!mounted) return;
    await _uploadHere(files.map((f) => f.path).whereType<String>().toList());
  }

  Future<void> _downloadSelection(List<String> paths) async {
    if (_sftpActions == null || _sftpActions!.busy || paths.isEmpty) return;
    final directory = await pickDirectoryPath(
      dialogTitle: context.tr.selectDownloadLocation,
    );
    if (directory == null || !mounted) return;
    await _withSftpSelection(
      (a, entries) => a.download(context, entries, directory),
      paths: paths,
    );
  }

  /// Services whose createDirectory accepts this browser's tab paths. An SMB
  /// host lists shares, which cannot hold a folder, so SMB needs a share.
  bool get _canCreateFolder {
    if (_networkBrowsingBloc.state.currentService?.isConnected != true) {
      return false;
    }
    final segments = _currentPath
        .split('/')
        .where((s) => s.isNotEmpty)
        .toList();
    if (segments.length < 3) return false;
    return switch (segments[1].toUpperCase()) {
      'FTP' || 'SFTP' => true,
      'SMB' => segments.length > 3,
      _ => false,
    };
  }

  Future<void> _createFolder() async {
    final service = _networkBrowsingBloc.state.currentService;
    if (service == null || !_canCreateFolder) return;
    final tr = context.tr;
    final name = await RouteUtils.showAcrylicDialog<String>(
      context: context,
      builder: (_) => SftpNameDialog(
        title: tr.newFolder,
        icon: PhosphorIconsLight.folderPlus,
        action: tr.create,
        placeholder: tr.folderName,
        initial: '',
      ),
    );
    if (!mounted || name == null || name.isEmpty) return;
    if (name == '.' ||
        name == '..' ||
        name.contains('/') ||
        name.contains('\\')) {
      AppToast.error(context, tr.sshInvalidFolderName);
      return;
    }
    final parent = _currentPath.endsWith('/')
        ? _currentPath.substring(0, _currentPath.length - 1)
        : _currentPath;
    try {
      final created = await service.createDirectory('$parent/$name');
      if (!mounted) return;
      if (created) {
        _refreshFileList();
      } else {
        AppToast.error(context, tr.errorCreatingFolder(name));
      }
    } catch (e) {
      if (mounted) AppToast.error(context, tr.errorCreatingFolder('$e'));
    }
  }

  void _refreshFileList() {
    // Clear network thumbnail caches so that thumbnails are regenerated
    NetworkThumbnailHelper().clearCache();

    // Force reload even if same path by resetting flags
    setState(() {
      _isLoadingStarted = false;
    });

    _loadNetworkDirectory();
  }

  void _loadNetworkDirectory() {
    if (mounted &&
        (!_isLoadingStarted || _networkBrowsingBloc.state.hasError) &&
        _currentPath.startsWith('#network/')) {
      setState(() {
        _isLoadingStarted = true;
      });

      // Reset thumbnail loading state when loading a new directory
      ThumbnailLoader.resetPendingCount();
      _hasPendingThumbnails = false;

      // Don't set tab loading here - only set it when thumbnail loading starts
      // context.read<TabManagerBloc>().add(UpdateTabLoading(widget.tabId, true));
      _networkBrowsingBloc.add(NetworkDirectoryRequested(_currentPath));
    }
  }

  void _scheduleNetworkDirectoryLoad() {
    if (_isNetworkLoadScheduled) return;

    _isNetworkLoadScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _isNetworkLoadScheduled = false;
      if (!mounted) return;
      _loadNetworkDirectory();
    });
    // A post-frame callback alone waits for some other repaint, so Try again
    // on an idle error screen would otherwise never start the load.
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  // Add a method to check if there are any video/image files in the current state
  bool _hasVideoOrImageFiles(NetworkBrowsingState state) {
    final files = state.files ?? [];
    return files.any((file) => FileTypeUtils.isMediaFile(file.path));
  }

  void _showSearchTip(BuildContext context) {
    setState(() {
      _showSearchBar = true;
    });
  }

  void _toggleSearchBar(BuildContext context) {
    if (_showSearchBar) {
      setState(() {
        _showSearchBar = false;
      });
      return;
    }

    _showSearchTip(context);
  }

  void _openOrFocusSearch() {
    if (!_showSearchBar) setState(() => _showSearchBar = true);
    _searchFocusNode.requestFocus();
  }

  void _navigateToPath(String path, {bool updateHistory = true}) {
    if (!path.startsWith('#network/')) {
      if (updateHistory) {
        final tabs = context.read<TabManagerBloc>();
        tabs.add(UpdateTabPath(widget.tabId, path));
        if (path == '#home' || path == '#network') {
          final l10n = AppLocalizations.of(context)!;
          tabs.add(
            UpdateTabName(
              widget.tabId,
              path == '#home' ? l10n.homeTab : l10n.networkTab,
            ),
          );
        }
      }
      _currentPath = path;
      return;
    }
    // Cancel any SMB thumbnail work from the previous folder to avoid
    // background SMB operations interfering with the next directory listing.
    if (Platform.isAndroid || Platform.isIOS) {
      if (_currentPath.toLowerCase().startsWith('#network/smb/')) {
        NetworkThumbnailHelper().cancelAllRequests();
        ThumbnailLoader.resetPendingCount();
        _hasPendingThumbnails = false;
      }
    }

    setState(() {
      _currentPath = path;
      _isLoadingStarted = false; // Reset loading flag for new path
      _isNavigationPending = true;
    });

    // Update the tab path (this will automatically handle navigation history)
    if (updateHistory) {
      context.read<TabManagerBloc>().add(UpdateTabPath(widget.tabId, path));
    }

    _scheduleNetworkDirectoryLoad();

    final pathParts = path.split('/');
    final lastPart = pathParts.lastWhere(
      (part) => part.isNotEmpty,
      orElse: () => AppLocalizations.of(context)!.networkTab,
    );
    final tabName = lastPart.isEmpty
        ? AppLocalizations.of(context)!.networkTab
        : lastPart;

    context.read<TabManagerBloc>().add(UpdateTabName(widget.tabId, tabName));
  }

  Future<bool> _handleBackButton() async {
    final tabs = context.read<TabManagerBloc>();
    if (tabs.backNavigationToPath(widget.tabId) == null) {
      _navigateToPath('#home');
    }
    return false;
  }

  void _updatePath(String newPath) {
    if (_isHandlingPathUpdate) return;

    _isHandlingPathUpdate = true;
    _navigateToPath(newPath, updateHistory: false);
    _isHandlingPathUpdate = false;
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider.value(
      value: _selectionBloc,
      child: BlocListener<TabManagerBloc, TabManagerState>(
        listener: (context, tabManagerState) {
          final currentTab = tabManagerState.tabs.firstWhere(
            (tab) => tab.id == widget.tabId,
            orElse: () => TabData(id: '', name: '', path: ''),
          );

          if (currentTab.id.isNotEmpty && currentTab.path != _currentPath) {
            _updatePath(currentTab.path);
          }
        },
        child: PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, result) async {
            if (!didPop) {
              await _handleBackButton();
            }
          },
          child: BlocConsumer<NetworkBrowsingBloc, NetworkBrowsingState>(
            bloc: _networkBrowsingBloc,
            listenWhen: (previous, current) {
              // Only trigger listener when state actually changes
              return previous.isLoading != current.isLoading ||
                  previous.directories != current.directories ||
                  previous.files != current.files ||
                  previous.errorMessage != current.errorMessage ||
                  previous.currentPath != current.currentPath;
            },
            listener: (context, state) {
              // Check if there are any video/image files in the current directory
              final hasVideoOrImageFiles = _hasVideoOrImageFiles(state);

              // If no video/image files and we have pending thumbnails, reset the count
              if (!hasVideoOrImageFiles && _hasPendingThumbnails) {
                ThumbnailLoader.resetPendingCount();
                _hasPendingThumbnails = false;
              }

              // Only show tab loading when there are actual thumbnail tasks
              final isLoading = _hasPendingThumbnails;
              context.read<TabManagerBloc>().add(
                UpdateTabLoading(widget.tabId, isLoading),
              );

              if (!mounted) return;

              final bool shouldClearLoadingStarted =
                  !state.isLoading && _isLoadingStarted;
              final bool shouldClearNavigationPending =
                  _isNavigationPending &&
                  (state.hasError ||
                      (state.currentPath != null &&
                          state.currentPath == _currentPath));

              if (shouldClearLoadingStarted || shouldClearNavigationPending) {
                setState(() {
                  if (shouldClearLoadingStarted) {
                    _isLoadingStarted = false;
                  }
                  if (shouldClearNavigationPending) {
                    _isNavigationPending = false;
                  }
                });
              }
            },
            buildWhen: (previous, current) {
              // Only rebuild when state actually changes
              return previous.isLoading != current.isLoading ||
                  previous.directories != current.directories ||
                  previous.files != current.files ||
                  previous.errorMessage != current.errorMessage ||
                  previous.currentPath != current.currentPath;
            },
            builder: (context, state) {
              return _buildWithSelectionState(context, state);
            },
          ),
        ),
      ),
    );
  }

  Widget _buildWithSelectionState(
    BuildContext context,
    NetworkBrowsingState networkState,
  ) {
    return BlocBuilder<SelectionBloc, SelectionState>(
      builder: (context, selectionState) {
        final bool visualSelectionMode = isDesktopPlatform
            ? selectionState.selectedCount > 1
            : selectionState.isSelectionMode;
        List<Widget> actions = [];

        if (!visualSelectionMode) {
          actions.addAll(
            SharedActionBar.buildCommonActions(
              context: context,
              onSearchPressed: () => _toggleSearchBar(context),
              isSearchActive: _showSearchBar,
              onSortOptionSelected: _applySortOption,
              currentSortOption: _sortOption,
              viewMode: _viewMode,
              allowedViewModes: _viewModes,
              onViewModeToggled: _toggleViewMode,
              onViewModeSelected: _setViewMode,
              onRefresh: _refreshFileList,
              currentGridZoomLevel: _viewMode == ViewMode.grid
                  ? _gridZoomLevel
                  : null,
              onGridZoomChanged: _handleGridZoomChange,
              onColumnSettingsPressed: _viewMode == ViewMode.details
                  ? () {
                      _showColumnVisibilityDialog(context);
                    }
                  : null,
              onSelectionModeToggled: _toggleSelectionMode,
            ),
          );
        } else {
          // Selection mode actions
          actions.addAll([
            IconButton(
              icon: const Icon(PhosphorIconsLight.x),
              onPressed: _clearSelection,
            ),
            Text(
              AppLocalizations.of(
                context,
              )!.itemsSelected(selectionState.selectedCount),
            ),
            const Spacer(),
            IconButton(
              icon: const Icon(PhosphorIconsLight.checks),
              tooltip: AppLocalizations.of(context)!.selectAll,
              onPressed: () => _selectAll(networkState),
            ),
          ]);
        }

        return Focus(
          canRequestFocus: false,
          onKeyEvent: (_, event) {
            if (!TabFocusGate.isActiveTab(context)) {
              return KeyEventResult.ignored;
            }
            return FileKeyboardShortcuts.handle(
              isDesktop: _isDesktopMode,
              event: event,
              onSelectAll: () => _selectAll(networkState),
              onDelete: _sftpActions == null
                  ? null
                  : (_) => _withSftpSelection((a, e) => a.delete(context, e)),
              onCopy: _sftpActions == null
                  ? null
                  : () => _withSftpSelection((a, e) => a.hold(e, cut: false)),
              onCut: _sftpActions == null
                  ? null
                  : () => _withSftpSelection((a, e) => a.hold(e, cut: true)),
              onPaste: _sftpActions?.canPaste == true
                  ? () => _sftpActions!.paste(
                      context,
                      _sftpService!.resolveRemotePath(_currentPath),
                    )
                  : null,
            );
          },
          child: ScreenScaffold(
            selectionState: selectionState,
            isNetworkPath: true,
            isDesktop: _isDesktopMode,
            onClearSelection: _clearSelection,
            showRemoveTagsDialog: (_) {},
            showManageAllTagsDialog: (_) {},
            showDeleteConfirmationDialog: (_) =>
                _withSftpSelection((a, e) => a.delete(context, e)),
            showAppBar: widget.showAppBar,
            showSearchBar: _showSearchBar,
            searchBar: _buildSearchBar(context),
            pathNavigationBar: NetworkNavigationBar(
              tabId: widget.tabId,
              path: _currentPath,
              homePath: _currentPath.toLowerCase().startsWith('#network/sftp/')
                  ? '#ssh'
                  : '#home',
              allowPathEditing: true,
              onNavigate: _navigateToPath,
            ),
            actions: [
              if (_sftpActions != null)
                CbButton.icon(
                  key: const ValueKey('sftp-browser-delete-selection'),
                  icon: PhosphorIconsLight.trash,
                  tooltip: context.tr.delete,
                  size: CbButtonSize.sm,
                  onPressed:
                      selectionState.selectedCount == 0 || _sftpActions!.busy
                      ? null
                      : () =>
                            _withSftpSelection((a, e) => a.delete(context, e)),
                ),
              if (_canCreateFolder)
                CbButton.icon(
                  key: const ValueKey('network-browser-new-folder'),
                  icon: PhosphorIconsLight.folderPlus,
                  tooltip: context.tr.newFolder,
                  onPressed: _createFolder,
                ),
              if (_sftpActions != null)
                CbButton.icon(
                  key: const ValueKey('network-browser-upload'),
                  icon: PhosphorIconsLight.uploadSimple,
                  tooltip: context.tr.sshUploadToServer,
                  onPressed: _sftpActions!.busy ? null : _pickAndUpload,
                ),
              CbButton.icon(
                icon: PhosphorIconsLight.plugs,
                tooltip: AppLocalizations.of(context)!.networkConnections,
                onPressed: () => _navigateToPath('#network'),
              ),
              if (!networkState.hasError)
                ...actions
              else
                CbButton.icon(
                  icon: PhosphorIconsLight.arrowClockwise,
                  tooltip: AppLocalizations.of(context)!.refresh,
                  onPressed: _scheduleNetworkDirectoryLoad,
                ),
            ],
            body: FileViewShell(
              viewMode: _viewMode,
              onViewScaleDelta: _handleViewScaleDelta,
              onMouseBack: _handleBackButton,
              onMouseForward: _handleMouseForwardButton,
              onRefresh: _refreshFileList,
              onSelectAll: () => _selectAll(networkState),
              onCopy: _sftpActions == null
                  ? null
                  : () => _withSftpSelection((a, e) => a.hold(e, cut: false)),
              onCut: _sftpActions == null
                  ? null
                  : () => _withSftpSelection((a, e) => a.hold(e, cut: true)),
              onPaste: _sftpActions?.canPaste == true
                  ? () => _sftpActions!.paste(
                      context,
                      _sftpService!.resolveRemotePath(_currentPath),
                    )
                  : null,
              onDelete: _sftpActions == null
                  ? null
                  : ({required permanent}) =>
                        _withSftpSelection((a, e) => a.delete(context, e)),
              onRename: _sftpActions == null
                  ? null
                  : () => _withSftpSelection((a, e) async {
                      if (e.length == 1) await a.rename(context, e.single);
                    }),
              onSearch: _openOrFocusSearch,
              onEscape: selectionState.selectedCount > 0
                  ? () {
                      _clearSelection();
                      _sftpActions?.cancelClipboard();
                    }
                  : _showSearchBar
                  ? () => setState(() {
                      _showSearchBar = false;
                    })
                  : null,
              child: ClipRect(
                child: Material(
                  type: MaterialType.transparency,
                  child: FileContextMenuExtension(
                    // Sessions with their own file actions keep native ones,
                    // which expect local paths, out of the menu.
                    isVirtual: (path) =>
                        _sftpActions != null ||
                        path.startsWith('#network/SFTP/'),
                    sections: (_, paths) => _contextMenuSections(
                      paths.length == 1 &&
                              _selectionBloc.state.isPathSelected(paths.single)
                          ? _selectionBloc.state.allSelectedPaths
                          : paths,
                    ),
                    onOpen: (file) => _handleFileOpen(context, file),
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onSecondaryTapUp: (details) => _showContextMenu(
                        context,
                        details.globalPosition,
                        null,
                      ),
                      child: _wrapUploadDrop(
                        _buildBody(context, networkState, selectionState),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            floatingActionButton: _isDesktopMode
                ? null
                : _buildFloatingActionButton(selectionState),
          ),
        );
      },
    );
  }

  Widget _buildSearchBar(BuildContext context) {
    return SizedBox(
      height: 40,
      child: SearchTextField(
        controller: _searchController,
        focusNode: _searchFocusNode,
        autofocus: true,
        textAlignVertical: TextAlignVertical.center,
        decoration: InputDecoration(
          hintText: AppLocalizations.of(context)!.searchByFilename,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12),
          prefixIcon: const Icon(PhosphorIconsLight.magnifyingGlass, size: 20),
          suffixIcon: _searchController.text.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(PhosphorIconsLight.broom),
                  tooltip: AppLocalizations.of(context)!.clearSearch,
                  onPressed: () {
                    setState(() {
                      _searchController.clear();
                    });
                  },
                ),
        ).flat(context, radius: 16),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    NetworkBrowsingState state,
    SelectionState selectionState,
  ) {
    if (_enableVerboseLogs) {
      debugPrint("NetworkBrowserScreen: _buildBody called with state:");
      debugPrint("  - isLoading: ${state.isLoading}");
      debugPrint("  - isLoadingMore: ${state.isLoadingMore}");
      debugPrint("  - hasError: ${state.hasError}");
      debugPrint("  - directories: ${state.directories?.length ?? 'null'}");
      debugPrint("  - files: ${state.files?.length ?? 'null'}");
      debugPrint("  - currentPath: ${state.currentPath}");
      if (state.hasError) {
        debugPrint("NetworkBrowserScreen: Error - ${state.errorMessage}");
      }
    }

    final bool isStatePathOutOfSync =
        state.currentPath != null && state.currentPath != _currentPath;

    final bool shouldShowSkeleton =
        !state.hasError &&
        (_arePreferencesLoading ||
            _isNavigationPending ||
            (state.isLoading && !state.hasContent) ||
            isStatePathOutOfSync);

    Widget content;

    if (shouldShowSkeleton) {
      content = FluentBackground.container(
        context: context,
        child: SkeletonHelper.files(
          viewMode: _viewMode,
          gridZoomLevel: _gridZoomLevel,
          layoutKnown: !_arePreferencesLoading,
        ),
      );
    } else if (state.hasError) {
      content = FluentBackground.container(
        context: context,
        blurAmount: 5.0,
        child: NetworkRecoveryView(
          path: _currentPath,
          errorMessage:
              state.errorMessage ?? AppLocalizations.of(context)!.unknownError,
          onRetry: _scheduleNetworkDirectoryLoad,
          onConnections: () => _navigateToPath('#network'),
          onHome: () => _navigateToPath('#home'),
        ),
      );
    } else {
      final List<FileSystemEntity> folders = _matchingEntities(
        state.directories,
      );
      final List<FileSystemEntity> files = _matchingEntities(state.files);

      if (folders.isEmpty && files.isEmpty && !state.isLoading) {
        // An empty folder simply shows nothing — no "empty folder" label.
        content = FluentBackground.container(
          context: context,
          child: _searchController.text.trim().isEmpty
              ? const SizedBox.shrink()
              : Center(
                  child: Text(
                    AppLocalizations.of(context)!.noFilesFoundQuery({
                      'query': _searchController.text.trim(),
                    }),
                  ),
                ),
        );
      } else {
        final Widget contentView = _buildContentView(
          folders: folders,
          files: files,
        );

        content = Stack(
          clipBehavior: Clip.none,
          children: [
            FluentBackground(
              blurAmount: 8.0,
              opacity: _viewMode == ViewMode.list && isDesktopPlatform
                  ? 0
                  : 0.2,
              backgroundColor: _viewMode == ViewMode.list && isDesktopPlatform
                  ? Colors.transparent
                  : null,
              enableBlur: _viewMode != ViewMode.list || !isDesktopPlatform,
              child: DragSelectionRegion(
                controller: _dragSelection,
                enabled: isDesktopPlatform,
                child: GestureDetector(
                  onTap: () {
                    if (selectionState.selectedCount > 0) {
                      _clearSelection();
                    }
                  },
                  onSecondaryTapUp: (details) {
                    _showContextMenu(context, details.globalPosition, null);
                  },
                  behavior: HitTestBehavior.translucent,
                  child: Column(
                    children: [
                      Expanded(child: contentView),
                      if (state.isLoadingMore)
                        Container(
                          padding: const EdgeInsets.symmetric(vertical: 8.0),
                          child: const Center(child: CbLoadingText()),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      }
    }

    final bool showTopLoadingBar =
        _isNavigationPending || state.isLoading || state.isLoadingMore;

    return Stack(
      alignment: Alignment.bottomCenter,
      children: [
        content,
        if (showTopLoadingBar)
          const Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: LinearProgressIndicator(minHeight: 2.0),
          ),
        if (selectionState.selectedCount > 1 && isDesktopPlatform)
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: SelectionSummaryTooltip(
              showTotalSize: false,
              selectedFileCount: selectionState.selectedFilePaths.length,
              selectedFolderCount: selectionState.selectedFolderPaths.length,
              selectedFilePaths: selectionState.selectedFilePaths.toList(),
              selectedFolderPaths: selectionState.selectedFolderPaths.toList(),
            ),
          ),
      ],
    );
  }

  Widget _buildContentView({
    required List<FileSystemEntity> folders,
    required List<FileSystemEntity> files,
  }) {
    final state = _networkBrowsingBloc.state;
    final key = (
      state.directories,
      state.files,
      _currentPath,
      _searchController.text,
      _viewMode,
      _gridZoomLevel,
      _columnVisibility,
      _sortOption,
      Theme.of(context),
      Localizations.localeOf(context),
      MediaQuery.sizeOf(context),
    );
    // Rows subscribe to selection separately, so dragging can reuse the layout.
    if (_cachedContentView != null && _cachedContentKey == key) {
      return _cachedContentView!;
    }
    _cachedContentKey = key;
    final items = <FileSystemEntity>[...folders, ...files];
    final maxZoom = GridZoomConstraints.maxGridSizeForContext(
      context,
      mode: GridSizeMode.columns,
    );
    final crossAxisCount = _gridZoomLevel
        .clamp(UserPreferences.minGridZoomLevel, maxZoom)
        .toInt();
    final view = LayoutBuilder(
      builder: (context, constraints) =>
          BrowserLikeCollectionView<FileSystemEntity>(
            viewMode: _viewMode,
            useAdaptiveList: true,
            items: items,
            isDesktop: isDesktopPlatform,
            stackKey: _contentStackKey,
            onRefresh: () async => _refreshFileList(),
            scrollController: _scrollController,
            padding: const EdgeInsets.all(8.0),
            physics: const ClampingScrollPhysics(),
            gridCacheExtent: 1500,
            detailsCacheExtent: 800,
            listCacheExtent: 1200,
            itemIdentity: (item) => item.path,
            registerItemPosition: (_, _) {},
            measurePositions: false,
            dragSelectionOverlay: const SizedBox.shrink(),
            gridCrossAxisCount: GridZoomConstraints.columnCountForZoom(
              crossAxisCount,
              constraints.maxWidth - 16,
            ),
            gridChildAspectRatio: GridZoomConstraints.fileGridAspectRatio,
            listItemBuilder: (itemContext, item) => _selectableNetworkItem(
              item,
              (context, selection) => _buildListItem(context, item, selection),
            ),
            gridItemBuilder: (itemContext, item) => _selectableNetworkItem(
              item,
              (context, selection) => _buildGridItem(context, item, selection),
            ),
            detailsItemBuilder: (itemContext, item) => _selectableNetworkItem(
              item,
              (context, selection) =>
                  _buildDetailsItem(context, item, selection),
            ),
            treeIsLeaf: (item) => item is File,
            treeChildrenLoader: _loadNetworkChildren,
            treeItemBuilder: (itemContext, node, depth) =>
                _selectableNetworkItem(
                  node.data,
                  (context, _) => _buildNetworkTreeRow(context, node, depth),
                ),
            detailsHeader: _viewMode == ViewMode.details
                ? folder_list_components.DetailsColumnsHeader(
                    sortOption: _sortOption,
                    supportsMetadataSort: false,
                    onSortOptionSelected: _applySortOption,
                    // Matches the list padding.
                    horizontalPadding: 8.0,
                  )
                : null,
          ),
    );
    if (_viewMode != ViewMode.details) return _cachedContentView = view;
    return _cachedContentView = folder_list_components.DetailsLayoutHost(
      columns: _columnVisibility,
      onChanged: _applyColumnVisibility,
      child: view,
    );
  }

  Widget _selectableNetworkItem(
    FileSystemEntity item,
    Widget Function(BuildContext, SelectionState) builder,
  ) {
    final service = _networkBrowsingBloc.state.currentService;
    return BlocSelector<SelectionBloc, SelectionState, (bool, bool, bool)>(
      bloc: _selectionBloc,
      selector: (state) => (
        state.isPathSelected(item.path),
        state.selectedCount > 1,
        state.isSelectionMode,
      ),
      builder: (context, _) {
        if (item is File && service is FTPService) {
          return StreamBuilder<String>(
            stream: service.editedFileChanges.where(
              (path) => path == item.path,
            ),
            builder: (context, _) => builder(context, _selectionBloc.state),
          );
        }
        return builder(context, _selectionBloc.state);
      },
    );
  }

  void _handleGridZoomChange(int newZoomLevel) {
    final maxZoom = GridZoomConstraints.maxGridSizeForContext(
      context,
      mode: GridSizeMode.columns,
    );
    final clamped = newZoomLevel
        .clamp(UserPreferences.minGridZoomLevel, maxZoom)
        .toInt();
    _saveGridZoomSetting(clamped);
  }

  /// Unified Ctrl+scroll spectrum handler: walks tree↔detail↔list↔grid and
  /// adjusts grid item size. `+1` = more spacious, `-1` = denser.
  void _handleViewScaleDelta(int delta) {
    if (delta == 0) return;
    final maxZoom = GridZoomConstraints.maxGridSizeForContext(
      context,
      mode: GridSizeMode.columns,
    );
    final result = ViewModeSpectrum.step(
      currentMode: _viewMode,
      currentZoom: _gridZoomLevel,
      // Network browser supports tree/details/list (no columns mode).
      supported: const {ViewMode.tree, ViewMode.details, ViewMode.list},
      delta: delta,
      minZoom: UserPreferences.minGridZoomLevel,
      maxZoom: maxZoom,
    );

    if (result.mode != _viewMode) {
      _setViewMode(result.mode);
    }
    if (result.gridZoomLevel != _gridZoomLevel) {
      _saveGridZoomSetting(result.gridZoomLevel);
    }
  }

  void _applySortOption(SortOption option) {
    setState(() {
      _sortOption = option;
    });
    _saveSortSetting(option);
    // Refresh the list with the new sort option
    _refreshFileList();
  }

  void _showColumnVisibilityDialog(BuildContext context) {
    SharedActionBar.showColumnVisibilityDialog(
      context,
      currentVisibility: _columnVisibility,
      onApply: _applyColumnVisibility,
    );
  }

  Future<void> _applyColumnVisibility(ColumnVisibility visibility) async {
    setState(() {
      _columnVisibility = visibility;
    });
    try {
      final UserPreferences prefs = UserPreferences.instance;
      await prefs.init();
      await prefs.setColumnVisibility(visibility);
    } catch (e) {
      // Reduced debug logging
    }
  }

  /// In-app file drags carry local paths; virtual and remote entries never
  /// leave their own browser.
  static bool _isLocalDragPath(String path) =>
      !path.startsWith('#') && p.isAbsolute(path);

  /// Files dropped from the desktop, or dragged in from a local file pane,
  /// are uploaded into the open folder.
  Widget _wrapUploadDrop(Widget child) {
    if (!_isDesktopMode || _sftpActions == null) return child;
    return DropTarget(
      // Visited tabs stay mounted at the same bounds in the shell's
      // IndexedStack, so a hidden tab must not take the drop.
      enable: TickerMode.valuesOf(context).enabled,
      onDragEntered: (_) => _osDropHover.value = true,
      onDragExited: (_) => _osDropHover.value = false,
      onDragDone: (details) {
        _osDropHover.value = false;
        unawaited(_uploadHere(details.files.map((f) => f.path).toList()));
      },
      child: DragTarget<List<String>>(
        onWillAcceptWithDetails: (details) =>
            _sftpActions?.busy == false &&
            details.data.isNotEmpty &&
            details.data.every(_isLocalDragPath),
        onAcceptWithDetails: (details) =>
            unawaited(_uploadHere(List.of(details.data))),
        builder: (context, candidates, _) => ValueListenableBuilder<bool>(
          valueListenable: _osDropHover,
          child: child,
          builder: (context, osHover, child) => Stack(
            fit: StackFit.passthrough,
            children: [
              child!,
              if (osHover || candidates.isNotEmpty)
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Theme.of(
                          context,
                        ).colorScheme.primary.withValues(alpha: .08),
                        border: Border.all(
                          color: Theme.of(context).colorScheme.primary,
                          width: 2,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _showContextMenu(BuildContext context, Offset position, String? path) {
    final selected = path == null || _selectionBloc.state.isPathSelected(path)
        ? _selectionBloc.state.allSelectedPaths
        : [path];
    showContextMenuPopup(
      context: context,
      globalPosition: position,
      sections: _contextMenuSections(selected),
    );
  }

  List<ContextMenuSection> _contextMenuSections(List<String> selected) {
    final tr = context.tr;
    final actions = _sftpActions;
    final canEditRemote =
        _isDesktopMode &&
        _networkBrowsingBloc.state.currentService?.serviceName == 'FTP' &&
        selected.length == 1 &&
        !_selectionBloc.state.selectedFolderPaths.contains(selected.single) &&
        !(_networkBrowsingBloc.state.directories ?? []).any(
          (directory) => directory.path == selected.single,
        );
    final editCoordinator = canEditRemote
        ? RemoteEditCoordinator.of(context)
        : null;
    final editPath = canEditRemote
        ? _sftpService?.resolveRemotePath(selected.single)
        : null;
    return [
      if (actions != null)
        ContextMenuSection(
          actions: [
            if (selected.length == 1)
              ContextMenuAction(
                id: 'open',
                label: tr.open,
                icon: PhosphorIconsLight.folderOpen,
                onSelected: (_) => _withSftpSelection((a, entries) {
                  if (entries.length != 1) return;
                  if (entries.single.isDirectory) {
                    _navigateToPath(selected.single);
                  } else {
                    _handleFileOpen(context, File(selected.single));
                  }
                }, paths: selected),
              ),
            if (canEditRemote)
              ContextMenuAction(
                id: 'edit-remote',
                label: RemoteEditStrings.of(context).title,
                icon: PhosphorIconsLight.pencilSimple,
                isEnabled: !actions.busy,
                onSelected: (_) => _openRemoteEdit(selected.single),
              ),
            if (editPath != null &&
                editCoordinator?.isEditing(actions.fs, editPath) == true)
              ContextMenuAction(
                id: 'stop-edit-remote',
                label: RemoteEditStrings.of(context).stop,
                icon: PhosphorIconsLight.stopCircle,
                isEnabled: editCoordinator!.canStop(actions.fs, editPath),
                onSelected: (_) => editCoordinator.stop(actions.fs, editPath),
              ),
            if (selected.isNotEmpty) ...[
              ContextMenuAction(
                id: 'cut',
                label: tr.cut,
                icon: PhosphorIconsLight.scissors,
                onSelected: (_) => _withSftpSelection(
                  (a, e) => a.hold(e, cut: true),
                  paths: selected,
                ),
              ),
              ContextMenuAction(
                id: 'copy',
                label: tr.copy,
                icon: PhosphorIconsLight.copy,
                onSelected: (_) => _withSftpSelection(
                  (a, e) => a.hold(e, cut: false),
                  paths: selected,
                ),
              ),
              ContextMenuAction(
                id: 'delete',
                label: tr.delete,
                icon: PhosphorIconsLight.trash,
                isDestructive: true,
                onSelected: (_) => _withSftpSelection(
                  (a, e) => a.delete(context, e),
                  paths: selected,
                ),
              ),
              ContextMenuAction(
                id: 'download',
                label: tr.sshDownloadToComputer,
                icon: PhosphorIconsLight.downloadSimple,
                onSelected: (_) => _downloadSelection(selected),
              ),
              if (selected.length == 1)
                ContextMenuAction(
                  id: 'rename',
                  label: tr.rename,
                  icon: PhosphorIconsLight.pencilSimple,
                  onSelected: (_) => _withSftpSelection((a, e) async {
                    if (e.length == 1) await a.rename(context, e.single);
                  }, paths: selected),
                ),
            ],
            if (actions.canPaste)
              ContextMenuAction(
                id: 'paste',
                label: tr.pasteHere,
                icon: PhosphorIconsLight.clipboardText,
                onSelected: (_) => actions.paste(
                  context,
                  _sftpService!.resolveRemotePath(_currentPath),
                ),
              ),
          ],
        ),
      ContextMenuSection(
        actions: [
          if (_canCreateFolder)
            ContextMenuAction(
              id: 'new-folder',
              label: tr.newFolder,
              icon: PhosphorIconsLight.folderPlus,
              onSelected: (_) => _createFolder(),
            ),
          if (_sftpActions != null)
            ContextMenuAction(
              id: 'upload',
              label: tr.sshUploadToServer,
              icon: PhosphorIconsLight.uploadSimple,
              onSelected: (_) => _pickAndUpload(),
            ),
          ContextMenuAction(
            id: 'refresh',
            label: tr.refresh,
            icon: PhosphorIconsLight.arrowClockwise,
            onSelected: (_) => _refreshFileList(),
          ),
        ],
      ),
    ];
  }

  Widget _buildFloatingActionButton(SelectionState selectionState) {
    return FloatingActionButton(
      heroTag: null, // Disable hero animation to avoid conflicts
      onPressed: _refreshFileList,
      child: const Icon(PhosphorIconsLight.arrowsClockwise),
    );
  }

  void _handleMouseForwardButton() {
    context.read<TabManagerBloc>().forwardNavigationToPath(widget.tabId);
  }

  void _handleFileOpen(BuildContext context, File file) {
    AppBusyCursor.pulse();
    final String filePath = file.path;
    final String extension = p.extension(filePath).toLowerCase();
    final String fileName = p.basename(filePath);

    debugPrint(
      "NetworkBrowserScreen: Opening file $filePath with extension $extension",
    );

    // Opening an editable FTP document must use the same monitored copy as
    // the explicit Edit action. Otherwise the editor saves an ordinary
    // download in smb_files and no upload confirmation can be triggered.
    if (_isDesktopMode &&
        _networkBrowsingBloc.state.currentService?.serviceName == 'FTP' &&
        _sftpActions != null &&
        _sftpService != null &&
        (FileTypeUtils.isTextFile(filePath) ||
            FileTypeUtils.isDocumentFile(filePath) ||
            FileTypeUtils.isSpreadsheetFile(filePath) ||
            FileTypeUtils.isPresentationFile(filePath))) {
      unawaited(_openRemoteEdit(filePath, ordinaryOpen: true));
      return;
    }

    // Preserve streaming and ordinary viewing for media and other protocols.
    StreamingHelper.instance.openFileWithStreaming(context, filePath, fileName);
  }

  Future<void> _openRemoteEdit(String path, {bool ordinaryOpen = false}) =>
      _withSftpSelection((actions, entries) async {
        if (entries.length != 1 || entries.single.isDirectory) return;
        final entry = entries.single;
        if (entry.isLink) {
          AppToast.warning(context, context.tr.sshTransferLinkSkipped);
          return;
        }
        if (ordinaryOpen && entry.size > RemoteEditSession.maxEditableBytes) {
          AppToast.warning(context, RemoteEditStrings.of(context).tooLarge);
          await StreamingHelper.instance.openFileWithStreaming(
            context,
            path,
            p.basename(path),
          );
          return;
        }
        final coordinator = RemoteEditCoordinator.of(context);
        final service = _networkBrowsingBloc.state.currentService;
        final session = RemoteEditSession(
          fs: actions.fs,
          remotePath: entry.path,
        );
        await coordinator.start(
          context,
          session,
          onUploaded: () {
            final synced = session.lastSynced;
            if (service is FTPService && synced != null) {
              service.recordUploadedEdit(
                source: session.fs,
                remotePath: session.remotePath,
                size: synced.size,
                syncedAt: synced.syncedAt,
              );
            }
          },
        );
      }, paths: [path]);

  Widget _wrapNetworkItem(
    FileSystemEntity item,
    bool isSelected,
    Widget child,
  ) {
    if (_sftpActions != null && _sftpService != null) {
      child = Opacity(
        opacity: _sftpActions!.isCut(_sftpService!.resolveRemotePath(item.path))
            ? 0.45
            : 1,
        child: child,
      );
    }
    child = SelectionGeometryItem(
      path: item.path,
      controller: _dragSelection,
      isFolder: item is Directory,
      child: child,
    );
    if (_viewMode == ViewMode.list && isDesktopPlatform) {
      return RepaintBoundary(child: child);
    }
    return RepaintBoundary(
      child: FluentBackground.container(
        context: context,
        padding: EdgeInsets.zero,
        blurAmount: 5.0,
        opacity: isSelected ? 0.8 : 0.6,
        backgroundColor: isSelected
            ? Theme.of(
                context,
              ).colorScheme.primaryContainer.withValues(alpha: 0.6)
            : Theme.of(context).cardColor.withValues(alpha: 0.4),
        child: child,
      ),
    );
  }

  Widget _buildGridItem(
    BuildContext itemContext,
    FileSystemEntity item,
    SelectionState selectionState,
  ) {
    final isSelected = selectionState.isPathSelected(item.path);
    if (item is Directory) {
      return KeyedSubtree(
        key: ValueKey('folder-grid-${item.path}'),
        child: _wrapNetworkItem(
          item,
          isSelected,
          folder_list_components.FolderGridItem(
            key: ValueKey('folder-grid-item-${item.path}'),
            folder: item,
            onNavigate: _navigateToPath,
            isSelected: isSelected,
            toggleFolderSelection: _toggleFolderSelection,
            isDesktopMode: _isDesktopMode,
            lastSelectedPath: selectionState.lastSelectedPath,
            clearSelectionMode: _clearSelection,
          ),
        ),
      );
    }

    final file = item as File;
    return KeyedSubtree(
      key: ValueKey('file-grid-${file.path}'),
      child: _wrapNetworkItem(
        item,
        isSelected,
        folder_list_components.FileGridItem(
          key: ValueKey('file-grid-item-${file.path}'),
          file: file,
          onFileTap: (openedFile, _) =>
              _handleFileOpen(itemContext, openedFile),
          isSelected: isSelected,
          isSelectionMode: isDesktopPlatform
              ? selectionState.selectedCount > 1
              : selectionState.isSelectionMode,
          toggleFileSelection: _toggleFileSelection,
          toggleSelectionMode: _toggleSelectionMode,
          isDesktopMode: _isDesktopMode,
          lastSelectedPath: selectionState.lastSelectedPath,
        ),
      ),
    );
  }

  Widget _buildDetailsItem(
    BuildContext itemContext,
    FileSystemEntity item,
    SelectionState selectionState,
  ) {
    final isSelected = selectionState.isPathSelected(item.path);
    if (item is Directory) {
      return KeyedSubtree(
        key: ValueKey('folder-details-${item.path}'),
        child: _wrapNetworkItem(
          item,
          isSelected,
          folder_list_components.FolderDetailsItem(
            key: ValueKey('folder-details-item-${item.path}'),
            folder: item,
            onTap: _navigateToPath,
            isSelected: isSelected,
            toggleFolderSelection: _toggleFolderSelection,
            isDesktopMode: _isDesktopMode,
            lastSelectedPath: selectionState.lastSelectedPath,
            clearSelectionMode: _clearSelection,
            columnVisibility: _columnVisibility,
          ),
        ),
      );
    }

    final file = item as File;
    return KeyedSubtree(
      key: ValueKey('file-details-${file.path}'),
      child: _wrapNetworkItem(
        item,
        isSelected,
        folder_list_components.FileDetailsItem(
          key: ValueKey('file-details-item-${file.path}'),
          file: file,
          onTap: (openedFile, _) => _handleFileOpen(itemContext, openedFile),
          isSelected: isSelected,
          toggleFileSelection: _toggleFileSelection,
          state: FolderListState(_currentPath),
          showDeleteTagDialog: (_, _, _) {},
          showAddTagToFileDialog: (_, _) {},
          isDesktopMode: _isDesktopMode,
          lastSelectedPath: selectionState.lastSelectedPath,
          columnVisibility: _columnVisibility,
        ),
      ),
    );
  }

  Widget _buildListItem(
    BuildContext itemContext,
    FileSystemEntity item,
    SelectionState selectionState,
  ) {
    final isSelected = selectionState.isPathSelected(item.path);
    if (item is Directory) {
      return KeyedSubtree(
        key: ValueKey('folder-list-${item.path}'),
        child: _wrapNetworkItem(
          item,
          isSelected,
          folder_list_components.FolderItem(
            key: ValueKey('folder-list-item-${item.path}'),
            compact: isDesktopPlatform,
            showItemBackground: !isDesktopPlatform,
            folder: item,
            onTap: _navigateToPath,
            isSelected: isSelected,
            toggleFolderSelection: _toggleFolderSelection,
            isDesktopMode: _isDesktopMode,
            lastSelectedPath: selectionState.lastSelectedPath,
            clearSelectionMode: _clearSelection,
          ),
        ),
      );
    }

    final file = item as File;
    return KeyedSubtree(
      key: ValueKey('file-list-${file.path}'),
      child: _wrapNetworkItem(
        item,
        isSelected,
        folder_list_components.FileItem(
          key: ValueKey('file-list-item-${file.path}'),
          compact: isDesktopPlatform,
          showItemBackground: !isDesktopPlatform,
          file: file,
          state: FolderListState(_currentPath),
          isSelectionMode: isDesktopPlatform
              ? selectionState.selectedCount > 1
              : selectionState.isSelectionMode,
          isSelected: isSelected,
          toggleFileSelection: _toggleFileSelection,
          showDeleteTagDialog: (_, _, _) {},
          showAddTagToFileDialog: (_, _) {},
          onFileTap: (openedFile, _) =>
              _handleFileOpen(itemContext, openedFile),
          isDesktopMode: _isDesktopMode,
          lastSelectedPath: selectionState.lastSelectedPath,
        ),
      ),
    );
  }

  /// Lazy children loader for the network tree view.
  ///
  /// Reuses the active connection's `NetworkServiceBase.listDirectory`
  /// (the same call the navigation flow uses), then maps results into
  /// `TreeNode<FileSystemEntity>` with folders first, then files.
  Future<List<TreeNode<FileSystemEntity>>> _loadNetworkChildren(
    TreeNode<FileSystemEntity> node,
  ) async {
    final entity = node.data;
    if (entity is! Directory) return const [];
    final service = _networkBrowsingBloc.state.currentService;
    if (service == null) return const [];

    try {
      final contents = await service.listDirectory(entity.path);
      final folders = contents.whereType<Directory>().toList()
        ..sort(
          (a, b) => a.path
              .split('/')
              .last
              .toLowerCase()
              .compareTo(b.path.split('/').last.toLowerCase()),
        );
      final files = contents.whereType<File>().toList()
        ..sort(
          (a, b) => a.path
              .split('/')
              .last
              .toLowerCase()
              .compareTo(b.path.split('/').last.toLowerCase()),
        );
      return [
        ...folders.map(
          (d) => TreeNode<FileSystemEntity>(id: d.path, data: d, isLeaf: false),
        ),
        ...files.map(
          (f) => TreeNode<FileSystemEntity>(id: f.path, data: f, isLeaf: true),
        ),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// Compact row for the network tree.
  Widget _buildNetworkTreeRow(
    BuildContext itemContext,
    TreeNode<FileSystemEntity> node,
    int depth,
  ) {
    final entity = node.data;
    final isDir = entity is Directory;
    final segments = entity.path
        .split(RegExp(r'[\\/]+'))
        .where((s) => s.isNotEmpty)
        .toList();
    final name = segments.isEmpty ? entity.path : segments.last;
    final theme = Theme.of(itemContext);

    final selected = _selectionBloc.state.isPathSelected(entity.path);
    return _wrapNetworkItem(
      entity,
      selected,
      OptimizedInteractionLayer(
        onSecondaryTapUp: (details) =>
            _showContextMenu(itemContext, details.globalPosition, entity.path),
        onTap: () {
          if (isDesktopPlatform) {
            final keyboard = HardwareKeyboard.instance;
            if (isDir) {
              _toggleFolderSelection(
                entity.path,
                ctrlSelect: keyboard.isControlPressed || keyboard.isMetaPressed,
                shiftSelect: keyboard.isShiftPressed,
              );
            } else {
              _toggleFileSelection(
                entity.path,
                ctrlSelect: keyboard.isControlPressed || keyboard.isMetaPressed,
                shiftSelect: keyboard.isShiftPressed,
              );
            }
          } else if (isDir) {
            _navigateToPath(entity.path);
          }
        },
        onDoubleTap: () {
          if (isDir) {
            _navigateToPath(entity.path);
          } else if (entity is File) {
            _handleFileOpen(itemContext, entity);
          }
        },
        child: Row(
          children: [
            Icon(
              isDir ? PhosphorIconsLight.folder : PhosphorIconsLight.file,
              size: 14,
              color: isDir
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                name,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isDir ? FontWeight.w500 : FontWeight.normal,
                  color: theme.colorScheme.onSurface,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
