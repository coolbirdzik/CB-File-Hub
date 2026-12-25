import 'package:cb_file_manager/design_system/primitives/cb_loading_text.dart';
import 'package:cb_file_manager/design_system/primitives/cb_popover_transition.dart';
import 'package:material_ui/material_ui.dart';
import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'dart:async';
import 'package:flutter/services.dart'; // Import for keyboard shortcuts
import 'package:flutter_bloc/flutter_bloc.dart';
import 'dart:io';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:window_manager/window_manager.dart';
import 'package:cb_file_manager/helpers/ui/frame_timing_optimizer.dart';
import 'tab_manager.dart';
import 'tab_data.dart';
import 'tab_paths.dart';
import 'tab_content_overlay.dart';
import 'tab_focus_gate.dart';
import 'tab_keyboard_shortcuts.dart';
import 'tab_command_palette.dart';
import 'tab_pane_state.dart';
import '../../drawer.dart';
import 'package:cb_file_manager/helpers/core/user_preferences.dart';
import 'tabbed_folder/tabbed_folder_list_screen.dart';
import 'package:flutter/gestures.dart'; // Import for mouse scrolling
import '../desktop/scrollable_tab_bar.dart'; // Import our custom ScrollableTabBar
import '../desktop/desktop_tab_drag_data.dart';
import '../desktop/tab_drag_overlay_controller.dart';
import '../mobile/mobile_tab_view.dart'; // Import giao diện mobile kiểu Chrome
import 'package:cb_file_manager/config/languages/app_localizations.dart'; // Import AppLocalizations
import 'package:cb_file_manager/config/translation_helper.dart'; // Import translation helper
import 'package:cb_file_manager/config/languages/current_localizations.dart';
import 'package:cb_file_manager/services/torrent/torrent_launch_request.dart';
import 'package:cb_file_manager/config/design_system_config.dart';
import 'package:cb_file_manager/ui/screens/system_screen_router.dart'; // Import system screen router
import 'package:cb_file_manager/helpers/files/archive_path_utils.dart';
import 'package:cb_file_manager/ui/components/common/app_toast.dart';
import 'package:cb_file_manager/design_system/primitives/cb_dialog.dart';
import 'package:cb_file_manager/design_system/fluent_chrome_surface.dart';
import 'package:cb_file_manager/design_system/fluent_surface_tokens.dart';
import 'package:cb_file_manager/design_system/tokens/cb_geometry_tokens.dart';
// import 'package:cb_file_manager/widgets/test_native_streaming.dart'; // Test widget removed
import '../../utils/route.dart';
import '../../screens/home/home_screen.dart'; // Import home screen
import 'package:cb_file_manager/core/service_locator.dart';
import 'package:cb_file_manager/services/windowing/desktop_windowing_service.dart';
import 'package:cb_file_manager/services/windowing/window_startup_payload.dart';
import 'package:cb_file_manager/services/windowing/windows_native_tab_drag_drop_service.dart';
import 'package:cb_file_manager/services/windowing/windows_engine_host.dart';
import 'package:cb_file_manager/services/windowing/windows_shared_engine_windows.dart';
import 'tab_window_transfer.dart';
import 'package:cb_file_manager/ui/widgets/drawer/cubit/drawer_cubit.dart';
import 'package:cb_file_manager/ui/widgets/thumbnail_loader.dart';
import 'split_pane_view.dart'; // Split-pane view
import '../../screens/ai_chat/ai_panel_controller.dart';
import '../../screens/ai_chat/ai_side_panel.dart';
import '../../components/common/operation_progress_overlay.dart';
import '../../components/common/link_vr_mode_button.dart';
import 'package:cb_file_manager/services/quest/link_vr_player.dart';
import '../../components/common/macos_traffic_light_inset.dart';
import '../components/tab_inactive_indicator.dart';
import '../components/tab_always_active_indicator.dart';
import 'package:cb_file_manager/services/tab_activity/tab_activity_manager.dart';
import 'package:cb_file_manager/design_system/primitives/cb_tooltip.dart';
import 'package:cb_file_manager/design_system/primitives/cb_panel_reveal.dart';

// Create a custom scroll behavior that supports mouse wheel scrolling
class TabBarMouseScrollBehavior extends MaterialScrollBehavior {
  @override
  Set<PointerDeviceKind> get dragDevices => {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
    ...super.dragDevices,
  };
}

/// A screen that manages and displays tabbed content
class TabScreen extends StatefulWidget {
  const TabScreen({super.key, this.startupWorkspace});

  final StartupWorkspace? startupWorkspace;

  /// Seed the bloc before mounting the shell. No intermediate Home screen
  /// or per-tab persistence events while rebuilding a saved workspace.
  static TabManagerState initialTabState(
    StartupWorkspace workspace, {
    bool homeWhenEmpty = false,
  }) {
    final l10n = currentL10n;
    final tabs = <TabData>[];
    final prefix = DateTime.now().microsecondsSinceEpoch;
    String? activeId;
    final paths = workspace.paths.isEmpty && homeWhenEmpty
        ? const ['#home']
        : workspace.paths;
    for (final saved in paths) {
      // An association URL is a one-shot command. Never replay it on restore.
      final path = TorrentLaunchRequest.isPath(saved) ? '#torrents' : saved;
      final tab = TabData(
        id: 'tab_${prefix}_${tabs.length}',
        name: _TabScreenState._tabNameForRestoredPath(path, l10n),
        path: path,
      );
      tabs.add(tab);
      if (saved == workspace.activePath) activeId = tab.id;
    }
    return TabManagerState(
      tabs: tabs,
      activeTabId: activeId ?? tabs.firstOrNull?.id,
    );
  }

  @override
  State<TabScreen> createState() => _TabScreenState();
}

class _TabScreenState extends State<TabScreen> with TickerProviderStateMixin {
  // Drawer state variables
  bool _isDrawerPinned = false;
  String? _lastPersistedTabPath;
  bool _isRestoringTabs = true;
  final AiPanelController _aiPanelController = AiPanelController();

  // Key for the scaffold to control drawer programmatically
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final GlobalKey _tabStripAreaKey = GlobalKey();

  // Controller cho TabBar tích hợp
  late TabController _tabController;

  bool get _isDesktop =>
      Platform.isWindows || Platform.isLinux || Platform.isMacOS;
  bool get _useFluentDesktopShell =>
      _isDesktop &&
      DesignSystemConfig.enableFluentDesktopShell &&
      !DesignSystemConfig.enableLegacyMaterialDesktopShell;
  bool get _isSecondaryDesktopWindow =>
      WindowsSharedEngineScope.of(context)?.isAdditional == true ||
      (_isDesktop &&
          WindowsEngineHost.environment[WindowStartupPayload
                  .envSecondaryWindowKey] ==
              '1');

  final TabDragOverlayController _windowDropOverlay =
      TabDragOverlayController();

  /// Cached widget content belongs to this engine only.
  final Map<String, _CachedTabContent> _tabContentCache = {};

  /// One focus scope per tab, so keyboard shortcuts only ever reach the tab
  /// the user is looking at. See [TabFocusGate].
  final Map<String, FocusScopeNode> _tabFocusScopes =
      <String, FocusScopeNode>{};
  StreamSubscription<TabManagerState>? _tabStateSubscription;

  @override
  void initState() {
    super.initState();
    final bloc = context.read<TabManagerBloc>();
    final initial = bloc.state;
    final index = initial.tabs.indexWhere(
      (tab) => tab.id == initial.activeTabId,
    );
    _tabController = TabController(
      length: initial.tabs.length,
      initialIndex: index < 0 ? 0 : index,
      vsync: this,
    );
    var previous = initial;
    _tabStateSubscription = bloc.stream.listen((state) {
      final unchanged = _sameWorkspace(previous, state);
      previous = state;
      if (unchanged) return;
      unawaited(_persistLastOpenedTabPath(state));
    });
    if (widget.startupWorkspace != null) {
      _isRestoringTabs = false;
      _lastPersistedTabPath = initial.activeTab?.path;
      return;
    }
    if (initial.tabs.isNotEmpty) unawaited(_persistLastOpenedTabPath(initial));

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await Future.wait([
        _loadDrawerPreferences(),
        _restoreLastOpenedTabIfNeeded(),
      ]);
    });
  }

  bool _appliedInitialDrawer = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final workspace = widget.startupWorkspace;
    if (!_appliedInitialDrawer && workspace != null) {
      _isDrawerPinned =
          workspace.drawerPinned && MediaQuery.sizeOf(context).width >= 600;
      _appliedInitialDrawer = true;
    }
  }

  // Title, selection, thumbnail and loading changes are not persisted.
  static bool _sameWorkspace(TabManagerState before, TabManagerState after) {
    if (before.activeTabId != after.activeTabId ||
        before.tabs.length != after.tabs.length) {
      return false;
    }
    if (identical(before.tabs, after.tabs)) return true;
    for (var i = 0; i < before.tabs.length; i++) {
      if (before.tabs[i].path != after.tabs[i].path) return false;
    }
    return true;
  }

  @override
  void didUpdateWidget(TabScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Content removed: BlocBuilder now handles all TabController updates
    // based on TabManagerBloc state.
  }

  @override
  void dispose() {
    _windowDropOverlay.dispose();
    // Other windows may hold some of these tabs; they evict the rest.
    _tabContentCache.clear();
    for (final node in _tabFocusScopes.values) {
      node.dispose();
    }
    _tabFocusScopes.clear();
    _tabStateSubscription?.cancel();
    _tabStateSubscription = null;
    _tabController.dispose();
    _aiPanelController.dispose();
    super.dispose();
  }

  void _updateTabController(int tabCount) {
    final oldController = _tabController;

    // Determine the initialIndex for the new TabController based on current BLoC state.
    int newInitialIndex = 0;
    if (mounted) {
      // Ensure context is valid for reading BLoC
      final currentState = context.read<TabManagerBloc>().state;
      if (currentState.activeTabId != null && tabCount > 0) {
        final activeIndexFromBloc = currentState.tabs.indexWhere(
          (tab) => tab.id == currentState.activeTabId,
        );
        if (activeIndexFromBloc >= 0 && activeIndexFromBloc < tabCount) {
          newInitialIndex = activeIndexFromBloc;
        } else if (tabCount > 0) {
          // Fallback if activeId is somehow invalid
          newInitialIndex =
              (oldController.index < tabCount && oldController.index >= 0)
              ? oldController.index
              : tabCount - 1;
        }
      } else if (tabCount > 0) {
        // No activeTabId, but tabs exist
        newInitialIndex =
            (oldController.index < tabCount && oldController.index >= 0)
            ? oldController.index
            : 0;
      }
    } else if (tabCount > 0) {
      // Fallback if not mounted (less ideal)
      newInitialIndex =
          (oldController.index < tabCount && oldController.index >= 0)
          ? oldController.index
          : 0;
    }

    _tabController = TabController(
      length: tabCount,
      vsync: this,
      initialIndex: newInitialIndex, // Set based on BLoC's active tab
    );
    oldController.dispose();

    if (mounted) {
      // This setState is crucial for the UI to pick up the new _tabController instance
      setState(() {});
    }
  }

  void _clearTabSelectionWhenClickOutsideStrip(PointerDownEvent event) {
    if (!_isDesktop) return;
    if (event.kind != PointerDeviceKind.mouse) return;
    if (event.buttons != kPrimaryMouseButton) return;

    final bloc = context.read<TabManagerBloc>();
    if (bloc.state.selectedTabIds.isEmpty) return;

    final stripContext = _tabStripAreaKey.currentContext;
    final stripBox = stripContext?.findRenderObject() as RenderBox?;
    if (stripBox == null || !stripBox.hasSize) return;

    final stripOrigin = stripBox.localToGlobal(Offset.zero);
    final stripRect = stripOrigin & stripBox.size;
    if (!stripRect.contains(event.position)) {
      bloc.add(ClearTabSelection());
    }
  }

  // Load drawer preferences from storage
  Future<void> _loadDrawerPreferences() async {
    try {
      // Get the UserPreferences singleton instance without reinitializing
      final UserPreferences prefs = UserPreferences.instance;
      final drawerPinned = await prefs.getDrawerPinned();

      if (mounted) {
        setState(() {
          // Only set drawer to pinned if not on a small screen
          final bool isSmallScreen = MediaQuery.of(context).size.width < 600;
          _isDrawerPinned = isSmallScreen ? false : drawerPinned;
        });
      }
    } catch (e) {
      debugPrint('Error loading drawer preferences: $e');
    }
  }

  Future<void> _restoreLastOpenedTabIfNeeded() async {
    try {
      if (_isSecondaryDesktopWindow) return;

      final tabBloc = context.read<TabManagerBloc>();
      if (tabBloc.state.tabs.isNotEmpty) return;

      final prefs = UserPreferences.instance;
      await prefs.init();
      final rememberWorkspace = await prefs.getRememberTabWorkspaceEnabled();
      if (!rememberWorkspace) return;

      // Restore all open tabs
      final lastOpenedTabs = await prefs.getLastOpenedTabsList();
      final lastActivePath = await prefs.getLastOpenedTabPath();

      if (!mounted) return;
      // Guard against a race with startupPayload tabs (desktop secondary window).
      // On mobile this check is safe because _isRestoringTabs prevents the
      // '#home' fallback from firing before this function completes.
      if (tabBloc.state.tabs.isNotEmpty) return;

      if (lastOpenedTabs.isNotEmpty) {
        for (final path in lastOpenedTabs) {
          final isLastActive = path == lastActivePath;
          tabBloc.add(
            AddTab(
              path: path,
              name: _tabNameForRestoredPath(path, context.tr),
              switchToTab: isLastActive,
            ),
          );
        }
      } else if (lastActivePath != null && lastActivePath.trim().isNotEmpty) {
        // Fallback for backward compatibility
        tabBloc.add(
          AddTab(
            path: lastActivePath,
            name: _tabNameForRestoredPath(lastActivePath, context.tr),
            switchToTab: true,
          ),
        );
      }
    } catch (e) {
      debugPrint('Error restoring last opened tab: $e');
    } finally {
      // Signal that the restore check is done so the mobile '#home' fallback
      // can fire on the next build if no tabs were restored.
      if (mounted) {
        setState(() => _isRestoringTabs = false);
        if (_isDesktop && locator.isRegistered<DesktopWindowingService>()) {
          locator<DesktopWindowingService>().workspaceRestored(
            context.read<TabManagerBloc>(),
          );
        }
      } else {
        _isRestoringTabs = false;
      }
    }
  }

  static String _tabNameForRestoredPath(String path, AppLocalizations l10n) {
    final deviceMedia = DeviceMediaPath.tryParse(path);
    if (deviceMedia != null) {
      return deviceMedia.isVideo ? l10n.videoGallery : l10n.imageGallery;
    }
    if (path == '#home') return l10n.homeTab;
    if (path == '#gallery') return l10n.imageGallery;
    if (path == '#video') return l10n.videoHubTitle;
    if (path == kSubtitleQueuePath) return l10n.subtitleQueueTitle;
    if (path == '#torrents' || path.startsWith('#torrents?')) {
      return l10n.torrents;
    }
    // The album/library screen renames the tab once its name has loaded.
    if (path == '#albums' || path.startsWith('#album/')) {
      return l10n.albums;
    }
    if (path.startsWith('#video-library')) return l10n.videoLibrary;
    if (path == '#tags') return l10n.tags;
    if (path == '#network') return l10n.networkTab;
    if (path == '#trash') return l10n.trashBin;
    if (isBackupSyncPath(path)) return l10n.backupAndSync;
    if (isDrivesPath(path)) return l10n.drivesTab;
    return _getStorageDisplayName(path);
  }

  Future<void> _persistLastOpenedTabPath(TabManagerState state) async {
    // The workspace is the main window's tabs.
    if (_isSecondaryDesktopWindow) return;
    try {
      final prefs = UserPreferences.instance;
      await prefs.init();
      final rememberWorkspace = await prefs.getRememberTabWorkspaceEnabled();
      if (!rememberWorkspace) {
        if (_lastPersistedTabPath != null) {
          await prefs.clearLastOpenedTabPath();
          await prefs.setLastOpenedTabsList([]);
          _lastPersistedTabPath = null;
        }
        return;
      }

      final activeTab = state.activeTab;
      if (activeTab == null) return;

      final path = activeTab.path.startsWith('#torrents?')
          ? '#torrents'
          : activeTab.path.trim();

      // Save all open tabs
      final allPaths = state.tabs
          .map(
            (t) =>
                t.path.startsWith('#torrents?') ? '#torrents' : t.path.trim(),
          )
          .where((p) => p.isNotEmpty)
          .toList();
      await prefs.setLastOpenedTabsList(allPaths);

      // Save active tab path
      if (path.isEmpty) return;

      final saved = await prefs.setLastOpenedTabPath(path);
      if (saved) {
        _lastPersistedTabPath = path;
      }
    } catch (e) {
      debugPrint('Error persisting last opened tab: $e');
    }
  }

  // Save drawer pinned state
  Future<void> _saveDrawerPinned(bool isPinned) async {
    try {
      // Get the UserPreferences singleton instance without reinitializing
      final UserPreferences prefs = UserPreferences.instance;
      await prefs.setDrawerPinned(isPinned);
    } catch (e) {
      debugPrint('Error saving drawer pinned state: $e');
    }
  }

  // Toggle drawer pin state
  void _toggleDrawerPin() {
    // Check if we're on a small screen
    final bool isSmallScreen = MediaQuery.of(context).size.width < 600;

    setState(() {
      // Only allow pinning on larger screens
      if (!isSmallScreen) {
        _isDrawerPinned = !_isDrawerPinned;
        _saveDrawerPinned(_isDrawerPinned);
      } else {
        // Force unpinned on small screens and show a message
        _isDrawerPinned = false;
        _saveDrawerPinned(false);

        // Show a message explaining why pinning isn't available
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final l10n = AppLocalizations.of(context)!;
          AppToast.warning(context, l10n.menuPinningOnlyLargeScreens);
        });
      }
    });
  }

  Widget _buildDesktopDrawerButton(BuildContext context) {
    final theme = Theme.of(context);
    final isDarkMode = theme.brightness == Brightness.dark;
    final tooltip = MaterialLocalizations.of(context).openAppDrawerTooltip;
    void onPressed() {
      _scaffoldKey.currentState?.openDrawer();
    }

    if (_useFluentDesktopShell) {
      return CbFluentTooltip(
        message: tooltip,
        child: fluent.IconButton(
          icon: Icon(
            PhosphorIconsLight.list,
            color: isDarkMode
                ? Colors.white.withValues(alpha: 0.9)
                : theme.colorScheme.onSurface,
            size: 20,
          ),
          style: fluent.ButtonStyle(
            shape: const WidgetStatePropertyAll(
              RoundedRectangleBorder(borderRadius: CbRadii.buttonAll),
            ),
            backgroundColor: WidgetStatePropertyAll(
              isDarkMode
                  ? Colors.white.withValues(alpha: 0.04)
                  : theme.colorScheme.onSurface.withValues(alpha: 0.05),
            ),
          ),
          iconButtonMode: fluent.IconButtonMode.small,
          onPressed: onPressed,
        ),
      );
    }

    return Tooltip(
      message: tooltip,
      child: IconButton(
        icon: Icon(
          PhosphorIconsLight.list,
          color: isDarkMode
              ? Colors.white.withValues(alpha: 0.9)
              : theme.colorScheme.onSurface,
          size: 20,
        ),
        style: IconButton.styleFrom(
          shape: const RoundedRectangleBorder(borderRadius: CbRadii.buttonAll),
          backgroundColor: isDarkMode
              ? Colors.white.withValues(alpha: 0.04)
              : theme.colorScheme.onSurface.withValues(alpha: 0.05),
        ),
        onPressed: onPressed,
      ),
    );
  }

  Widget _buildAgentToolbarButton(
    BuildContext context, {
    required bool isOpen,
    required VoidCallback onPressed,
  }) {
    final theme = Theme.of(context);
    final iconColor = isOpen
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurfaceVariant;
    final tooltip = context.tr.cbAgent;

    if (_useFluentDesktopShell) {
      return CbFluentTooltip(
        message: tooltip,
        child: fluent.IconButton(
          icon: Icon(PhosphorIconsLight.sparkle, color: iconColor, size: 20),
          style: fluent.ButtonStyle(
            shape: const WidgetStatePropertyAll(
              RoundedRectangleBorder(borderRadius: CbRadii.buttonAll),
            ),
            backgroundColor: WidgetStatePropertyAll(
              isOpen
                  ? theme.colorScheme.primary.withValues(alpha: 0.12)
                  : Colors.transparent,
            ),
          ),
          iconButtonMode: fluent.IconButtonMode.small,
          onPressed: onPressed,
        ),
      );
    }

    return Tooltip(
      message: tooltip,
      child: IconButton(
        icon: Icon(PhosphorIconsLight.sparkle, color: iconColor, size: 20),
        style: IconButton.styleFrom(
          shape: const RoundedRectangleBorder(borderRadius: CbRadii.buttonAll),
          backgroundColor: isOpen
              ? theme.colorScheme.primary.withValues(alpha: 0.12)
              : Colors.transparent,
        ),
        onPressed: onPressed,
      ),
    );
  }

  Widget _buildTabOptionsButton(BuildContext context) {
    final theme = Theme.of(context);
    const tooltip = 'Tab options';
    final backgroundColor = theme.colorScheme.primary.withValues(
      alpha: theme.brightness == Brightness.dark ? 0.06 : 0.07,
    );
    final icon = Icon(
      PhosphorIconsLight.dotsThree,
      color: theme.colorScheme.primary,
      size: 22,
    );
    void onPressed() {
      _showTabOptions(context);
    }

    if (_useFluentDesktopShell) {
      return CbFluentTooltip(
        message: tooltip,
        child: fluent.IconButton(
          icon: icon,
          style: fluent.ButtonStyle(
            shape: const WidgetStatePropertyAll(
              RoundedRectangleBorder(borderRadius: CbRadii.buttonAll),
            ),
            backgroundColor: WidgetStatePropertyAll(backgroundColor),
          ),
          iconButtonMode: fluent.IconButtonMode.small,
          onPressed: onPressed,
        ),
      );
    }

    return Tooltip(
      message: tooltip,
      child: IconButton(
        icon: icon,
        style: IconButton.styleFrom(
          shape: const RoundedRectangleBorder(borderRadius: CbRadii.buttonAll),
          backgroundColor: backgroundColor,
        ),
        onPressed: onPressed,
      ),
    );
  }

  Widget _buildEmptyTabAction(BuildContext context, ThemeData theme) {
    final label = context.tr.addNewTab;
    if (_useFluentDesktopShell) {
      return CbFluentTooltip(
        message: label,
        child: Semantics(
          button: true,
          label: label,
          // Icon-only, styled like the Material FAB below: a soft rounded
          // rect with symmetric padding rather than Button's own asymmetric
          // label padding.
          child: fluent.Button(
            style: const fluent.ButtonStyle(
              shape: WidgetStatePropertyAll(
                RoundedRectangleBorder(borderRadius: CbRadii.buttonAll),
              ),
              padding: WidgetStatePropertyAll(EdgeInsets.all(CbSpacing.md)),
            ),
            onPressed: _handleAddNewTab,
            child: const Icon(PhosphorIconsLight.plus),
          ),
        ),
      );
    }

    return FloatingActionButton(
      heroTag: null,
      onPressed: _handleAddNewTab,
      tooltip: label,
      elevation: 0,
      backgroundColor: theme.colorScheme.primary,
      shape: const RoundedRectangleBorder(borderRadius: CbRadii.buttonAll),
      child: const Icon(PhosphorIconsLight.plus, size: 24),
    );
  }

  // Xác định thiết bị là tablet hay điện thoại dựa trên kích thước màn hình
  bool _isTablet(BuildContext context) {
    // Desktop windows can be shorter than 600dp after a tear-off or resize.
    // Keep the mounted tab tree instead of swapping it for MobileTabView.
    return _isDesktop || MediaQuery.of(context).size.shortestSide >= 600;
  }

  // Method to close the current active tab
  void _handleCloseCurrentTab() {
    final state = context.read<TabManagerBloc>().state;
    final activeTab = state.activeTab;
    if (activeTab != null) {
      context.read<TabManagerBloc>().add(CloseTab(activeTab.id));
    }
  }

  // Method to switch to a specific tab by index
  void _handleSwitchToTab(int tabIndex) {
    final state = context.read<TabManagerBloc>().state;
    // Check if the tab index is valid
    if (tabIndex >= 0 && tabIndex < state.tabs.length) {
      // Switch to the tab
      context.read<TabManagerBloc>().add(SwitchToTab(state.tabs[tabIndex].id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final sharedEngineChild =
        WindowsSharedEngineScope.of(context)?.isAdditional ?? false;
    final useNativeTabDrag = Platform.isWindows && !sharedEngineChild;
    // Apply frame timing optimization before building the tabbed interface
    // This helps prevent the "Reported frame time is older than the last one" error
    FrameTimingOptimizer().optimizeBeforeHeavyOperation();

    // Xác định xem thiết bị có phải là tablet hay không
    final isTablet = _isTablet(context);
    final theme = Theme.of(context);
    // Match agent cleaner / side-menu chrome: use the acrylic-bridged scaffold
    // color so dynamic backdrop tint stays consistent across the window.
    final desktopBodyTintColor = _isDesktop
        ? theme.scaffoldBackgroundColor
        : null;
    final desktopTopBarColor = _isDesktop ? Colors.transparent : null;
    final desktopActiveTabColor = _isDesktop ? Colors.transparent : null;

    return AiPanelScope(
      controller: _aiPanelController,
      child: BlocProvider(
        create: (context) => DrawerCubit()
          ..loadStorageLocations(
            activeTabId: context.read<TabManagerBloc>().state.activeTabId,
          ),
        child: BlocListener<TabManagerBloc, TabManagerState>(
          listenWhen: (prev, curr) => prev.activeTabId != curr.activeTabId,
          listener: (context, state) {
            context.read<DrawerCubit>().setActiveTab(state.activeTabId);
            _aiPanelController.onActiveTabChanged(state.activeTabId);
          },
          child: BlocBuilder<TabManagerBloc, TabManagerState>(
            builder: (context, state) {
              // 1. Handle TabController LENGTH update (if needed)
              if (isTablet && _tabController.length != state.tabs.length) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) {
                    // Re-read latest state to ensure consistency for the update.
                    final latestStateForLengthUpdate = context
                        .read<TabManagerBloc>()
                        .state;
                    if (_tabController.length !=
                        latestStateForLengthUpdate.tabs.length) {
                      // _updateTabController now sets the correct initialIndex from BLoC state
                      _updateTabController(
                        latestStateForLengthUpdate.tabs.length,
                      );
                    }
                  }
                });
              }
              // 2. Handle TabController INDEX synchronization if length is already correct.
              // This covers cases where the active tab changes without a change in tab count.
              // If _updateTabController was just called, the new controller it created
              // should already have the correct initialIndex, making this animation redundant for that specific frame.
              // However, this handles clicks on tabs that don't change the tab count.
              else if (isTablet &&
                  state.activeTabId != null &&
                  state.tabs.isNotEmpty) {
                final activeIndexFromBloc = state.tabs.indexWhere(
                  (tab) => tab.id == state.activeTabId,
                );
                if (activeIndexFromBloc >= 0 &&
                    activeIndexFromBloc < _tabController.length) {
                  if (_tabController.index != activeIndexFromBloc) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) {
                        // Re-read state to ensure we're acting on the most current information.
                        final latestStateForSync = context
                            .read<TabManagerBloc>()
                            .state;
                        if (latestStateForSync.activeTabId != null &&
                            latestStateForSync.tabs.isNotEmpty &&
                            _tabController.length ==
                                latestStateForSync.tabs.length) {
                          // Check length again

                          final latestActiveIndex = latestStateForSync.tabs
                              .indexWhere(
                                (tab) =>
                                    tab.id == latestStateForSync.activeTabId,
                              );
                          if (latestActiveIndex >= 0 &&
                              latestActiveIndex < _tabController.length) {
                            if (_tabController.index != latestActiveIndex) {
                              _tabController.animateTo(latestActiveIndex);
                            }
                          }
                        }
                      }
                    });
                  }
                }
              }

              final shortcuts = tabKeyboardShortcuts();

              final Map<Type, Action<Intent>> actions = {
                CreateNewTabIntent: CallbackAction<CreateNewTabIntent>(
                  onInvoke: (CreateNewTabIntent intent) {
                    _handleAddNewTab();
                    return null;
                  },
                ),
                CreateNewWindowIntent: CallbackAction<CreateNewWindowIntent>(
                  onInvoke: (CreateNewWindowIntent intent) {
                    _handleNewWindow();
                    return null;
                  },
                ),
                OpenCommandPaletteIntent:
                    CallbackAction<OpenCommandPaletteIntent>(
                      onInvoke: (OpenCommandPaletteIntent intent) {
                        if (!_isDesktop) return null;
                        showTabCommandPalette(
                          context,
                          onNewTab: _handleAddNewTab,
                          onCloseTab: _handleCloseCurrentTab,
                          onNewWindow: _handleNewWindow,
                          onToggleSplitView: _handleToggleSplitView,
                        );
                        return null;
                      },
                    ),
                CloseTabIntent: CallbackAction<CloseTabIntent>(
                  onInvoke: (CloseTabIntent intent) => _handleCloseCurrentTab(),
                ),
                ReopenClosedTabIntent: CallbackAction<ReopenClosedTabIntent>(
                  onInvoke: (ReopenClosedTabIntent intent) {
                    context.read<TabManagerBloc>().add(ReopenClosedTab());
                    return null;
                  },
                ),
                SwitchToTabIntent: CallbackAction<SwitchToTabIntent>(
                  onInvoke: (SwitchToTabIntent intent) =>
                      _handleSwitchToTab(intent.tabIndex),
                ),
                CycleTabIntent: CallbackAction<CycleTabIntent>(
                  onInvoke: (intent) {
                    final state = context.read<TabManagerBloc>().state;
                    if (state.tabs.isEmpty) return null;
                    final index = state.tabs.indexWhere(
                      (tab) => tab.id == state.activeTabId,
                    );
                    _handleSwitchToTab(
                      index < 0
                          ? (intent.delta < 0 ? state.tabs.length - 1 : 0)
                          : (index + intent.delta) % state.tabs.length,
                    );
                    return null;
                  },
                ),
                ToggleSplitViewIntent: CallbackAction<ToggleSplitViewIntent>(
                  onInvoke: (ToggleSplitViewIntent intent) {
                    _handleToggleSplitView();
                    return null;
                  },
                ),
              };

              return Shortcuts(
                shortcuts: shortcuts,
                child: Actions(
                  actions: actions,
                  child: FocusScope(
                    autofocus: true,
                    child: Builder(
                      builder: (popContext) {
                        return PopScope(
                          canPop: false, // Always intercept back button
                          onPopInvokedWithResult: (didPop, result) async {
                            if (!didPop) {
                              try {
                                // First, check if there are any screens pushed on the active tab's navigator
                                // (like video player, image viewer, etc.)
                                final activeTab = state.activeTab;

                                if (activeTab != null) {
                                  final tabNavigatorState =
                                      activeTab.navigatorKey.currentState;
                                  if (tabNavigatorState != null &&
                                      tabNavigatorState.canPop()) {
                                    tabNavigatorState.pop();
                                    return;
                                  }
                                }

                                // Then check main navigator
                                final mainNavigator = Navigator.of(popContext);
                                if (mainNavigator.canPop()) {
                                  mainNavigator.pop();
                                  return;
                                }

                                // Handle tab navigation history
                                if (activeTab != null) {
                                  // Check if the active tab can navigate back
                                  if (activeTab.navigationHistory.length > 1) {
                                    // Use the proper backNavigationToPath method
                                    final tabManagerBloc = context
                                        .read<TabManagerBloc>();
                                    tabManagerBloc.backNavigationToPath(
                                      activeTab.id,
                                    );
                                    return;
                                  }
                                }

                                // At the root (no history): on Android ask
                                // before leaving the app.
                                if (Platform.isAndroid) {
                                  final l10n = AppLocalizations.of(context)!;
                                  final confirmed = await showCbConfirmDialog(
                                    context: context,
                                    title: l10n.exitApplicationTitle,
                                    message: l10n.exitApplicationConfirm,
                                    confirmLabel: l10n.exit,
                                    icon: PhosphorIconsLight.signOut,
                                    destructive: true,
                                  );
                                  if (confirmed != true) return;
                                }
                                SystemNavigator.pop();
                              } catch (e) {
                                debugPrint('Error in TabScreen PopScope: $e');
                              }
                            }
                          },
                          child: Listener(
                            behavior: HitTestBehavior.translucent,
                            onPointerDown:
                                _clearTabSelectionWhenClickOutsideStrip,
                            child: Scaffold(
                              key: _scaffoldKey,
                              backgroundColor: desktopBodyTintColor,
                              // Use Fluent controls for the desktop row when the
                              // Fluent host is active; helpers provide Material
                              // controls for the legacy desktop host.
                              appBar: isTablet
                                  ? PreferredSize(
                                      preferredSize: Size.fromHeight(
                                        FluentSurfaceTokens.tabBarHeight,
                                      ),
                                      child: Builder(
                                        builder: (context) {
                                          final FluentSurfaceTokens? chrome =
                                              _useFluentDesktopShell
                                              ? FluentSurfaceTokens.of(context)
                                              : null;
                                          final tabBar = Container(
                                            height: FluentSurfaceTokens
                                                .tabBarHeight,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                            ),
                                            decoration: BoxDecoration(
                                              color: desktopTopBarColor,
                                            ),
                                            child: Row(
                                              children: [
                                                if (Platform.isMacOS)
                                                  MacosTrafficLightInset(
                                                    barHeight:
                                                        FluentSurfaceTokens
                                                            .tabBarHeight,
                                                  ),
                                                if (!_isDrawerPinned)
                                                  Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                          right: 8,
                                                        ),
                                                    child:
                                                        _buildDesktopDrawerButton(
                                                          context,
                                                        ),
                                                  ),
                                                Expanded(
                                                  child: KeyedSubtree(
                                                    key: _tabStripAreaKey,
                                                    child: ScrollConfiguration(
                                                      // Always show ScrollableTabBar in the desktop command row.
                                                      // It handles its own content (tabs or add button) and window controls.
                                                      behavior:
                                                          TabBarMouseScrollBehavior(),
                                                      child: ScrollableTabBar(
                                                        controller:
                                                            _tabController, // Ensure this controller has the correct length
                                                        activeTabIndex: state
                                                            .tabs
                                                            .indexWhere(
                                                              (t) =>
                                                                  t.id ==
                                                                  state
                                                                      .activeTabId,
                                                            ),
                                                        barBackgroundColor:
                                                            desktopTopBarColor,
                                                        activeTabBackgroundColor:
                                                            desktopActiveTabColor,
                                                        onTabPrimaryClick: (index, shiftPressed) {
                                                          if (index >=
                                                              state
                                                                  .tabs
                                                                  .length) {
                                                            return;
                                                          }

                                                          final tabId = state
                                                              .tabs[index]
                                                              .id;
                                                          final bloc = context
                                                              .read<
                                                                TabManagerBloc
                                                              >();
                                                          final selectedIds =
                                                              state
                                                                  .selectedTabIds;
                                                          final keepMultiSelection =
                                                              _isDesktop &&
                                                              !shiftPressed &&
                                                              selectedIds
                                                                      .length >
                                                                  1 &&
                                                              selectedIds
                                                                  .contains(
                                                                    tabId,
                                                                  );

                                                          if (_isDesktop &&
                                                              shiftPressed) {
                                                            // Shift+click is additive:
                                                            // - First Shift selection includes current active tab.
                                                            // - Next Shift selections only add (do not toggle off).
                                                            if (selectedIds
                                                                .isEmpty) {
                                                              final activeId =
                                                                  state
                                                                      .activeTabId;
                                                              if (activeId !=
                                                                      null &&
                                                                  activeId !=
                                                                      tabId &&
                                                                  state.tabs.any(
                                                                    (tab) =>
                                                                        tab.id ==
                                                                        activeId,
                                                                  )) {
                                                                bloc.add(
                                                                  ToggleTabSelection(
                                                                    activeId,
                                                                  ),
                                                                );
                                                              }
                                                              bloc.add(
                                                                ToggleTabSelection(
                                                                  tabId,
                                                                ),
                                                              );
                                                            } else if (!selectedIds
                                                                .contains(
                                                                  tabId,
                                                                )) {
                                                              bloc.add(
                                                                ToggleTabSelection(
                                                                  tabId,
                                                                ),
                                                              );
                                                            }
                                                          } else if (_isDesktop &&
                                                              !keepMultiSelection) {
                                                            bloc.add(
                                                              ClearTabSelection(),
                                                            );
                                                          }

                                                          bloc.add(
                                                            SwitchToTab(tabId),
                                                          );
                                                        },
                                                        draggableTabs:
                                                            _isDesktop
                                                            ? state.tabs
                                                                  .map(
                                                                    (
                                                                      t,
                                                                    ) => DesktopTabDragData(
                                                                      tabId:
                                                                          t.id,
                                                                      tab: WindowTabPayload(
                                                                        path: t
                                                                            .path,
                                                                        name: t
                                                                            .name,
                                                                        highlightedFileName:
                                                                            t.highlightedFileName,
                                                                      ),
                                                                    ),
                                                                  )
                                                                  .toList(
                                                                    growable:
                                                                        false,
                                                                  )
                                                            : null,
                                                        selectedTabIds:
                                                            _isDesktop
                                                            ? state
                                                                  .selectedTabIds
                                                            : const <String>{},
                                                        onTabReorder: _isDesktop
                                                            ? (
                                                                fromIndex,
                                                                toIndex,
                                                              ) {
                                                                context
                                                                    .read<
                                                                      TabManagerBloc
                                                                    >()
                                                                    .add(
                                                                      ReorderTab(
                                                                        fromIndex:
                                                                            fromIndex,
                                                                        toIndex:
                                                                            toIndex,
                                                                      ),
                                                                    );
                                                              }
                                                            : null,
                                                        onNativeTabDragRequested:
                                                            useNativeTabDrag
                                                            ? _handleNativeTabDrag
                                                            : null,
                                                        externalTabDrop:
                                                            (useNativeTabDrag
                                                            ? WindowsNativeTabDragDropService
                                                                  .externalTabDrop
                                                            : null),
                                                        onTabDragStarted:
                                                            (_isDesktop &&
                                                                !Platform
                                                                    .isWindows)
                                                            ? (d) => unawaited(
                                                                _showWindowDropOverlay(
                                                                  context,
                                                                  d,
                                                                ),
                                                              )
                                                            : null,
                                                        onTabDragEnded:
                                                            (!Platform
                                                                .isWindows)
                                                            ? _removeWindowDropOverlay
                                                            : null,
                                                        onTabContextMenu: (index, pos) {
                                                          if (index <
                                                              state
                                                                  .tabs
                                                                  .length) {
                                                            unawaited(
                                                              _showDesktopTabContextMenu(
                                                                context:
                                                                    context,
                                                                tab: state
                                                                    .tabs[index],
                                                                globalPosition:
                                                                    pos,
                                                              ),
                                                            );
                                                          }
                                                        },
                                                        // Add tab close callback
                                                        onTabClose: (index) {
                                                          if (index <
                                                              state
                                                                  .tabs
                                                                  .length) {
                                                            context
                                                                .read<
                                                                  TabManagerBloc
                                                                >()
                                                                .add(
                                                                  CloseTab(
                                                                    state
                                                                        .tabs[index]
                                                                        .id,
                                                                  ),
                                                                );
                                                          }
                                                        },
                                                        // Keep the add tab button functionality
                                                        onAddTabPressed:
                                                            _handleAddNewTab,
                                                        leadingCaptionActions: [
                                                          const StatusCenterToolbarButton(),
                                                          if (LinkVrPlayer
                                                              .available)
                                                            LinkVrModeButton(
                                                              fluentStyle:
                                                                  _useFluentDesktopShell,
                                                            ),
                                                          if (!isAiChatPath(
                                                            state
                                                                    .activeTab
                                                                    ?.path ??
                                                                '',
                                                          ))
                                                            ListenableBuilder(
                                                              listenable:
                                                                  _aiPanelController,
                                                              builder: (context, _) {
                                                                final isOpen =
                                                                    _aiPanelController
                                                                        .isOpen;
                                                                return Padding(
                                                                  padding:
                                                                      const EdgeInsets.only(
                                                                        right:
                                                                            4.0,
                                                                      ),
                                                                  child: _buildAgentToolbarButton(
                                                                    context,
                                                                    isOpen:
                                                                        isOpen,
                                                                    onPressed: () {
                                                                      _aiPanelController.toggle(
                                                                        path: state
                                                                            .activeTab
                                                                            ?.path,
                                                                        tabId: state
                                                                            .activeTabId,
                                                                      );
                                                                    },
                                                                  ),
                                                                );
                                                              },
                                                            ),
                                                        ],
                                                        tabs: [
                                                          // Generate modern-style tabs from state.tabs
                                                          ...state.tabs.map((
                                                            tab,
                                                          ) {
                                                            final label = tab
                                                                .displayLabel;
                                                            return Tab(
                                                              height: 38,
                                                              child: Padding(
                                                                padding:
                                                                    const EdgeInsets.symmetric(
                                                                      horizontal:
                                                                          4,
                                                                    ),
                                                                child: Row(
                                                                  mainAxisSize:
                                                                      MainAxisSize
                                                                          .min,
                                                                  children: [
                                                                    if (tab
                                                                        .isLoading) ...[
                                                                      const SizedBox(
                                                                        width:
                                                                            14,
                                                                        height:
                                                                            14,
                                                                        child:
                                                                            CbLoadingText(),
                                                                      ),
                                                                      const SizedBox(
                                                                        width:
                                                                            6,
                                                                      ),
                                                                    ],
                                                                    Icon(
                                                                      tab.isPinned
                                                                          ? PhosphorIconsLight.pushPin
                                                                          : tab.icon ??
                                                                                PhosphorIconsLight.folder,
                                                                      size: 16,
                                                                    ),
                                                                    const SizedBox(
                                                                      width: 8,
                                                                    ),
                                                                    Flexible(
                                                                      child: CbTooltip(
                                                                        message:
                                                                            label,
                                                                        preferBelow:
                                                                            true,
                                                                        excludeFromSemantics:
                                                                            true,
                                                                        child: Text(
                                                                          label,
                                                                          maxLines:
                                                                              1,
                                                                          overflow:
                                                                              TextOverflow.ellipsis,
                                                                        ),
                                                                      ),
                                                                    ),
                                                                    const SizedBox(
                                                                      width: 4,
                                                                    ),
                                                                    TabAlwaysActiveIndicator(
                                                                      tabId: tab
                                                                          .id,
                                                                    ),
                                                                    TabInactiveIndicator(
                                                                      tabId: tab
                                                                          .id,
                                                                    ),
                                                                  ],
                                                                ),
                                                              ),
                                                            );
                                                          }),
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                // Tab command menu.
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                        right: 8.0,
                                                      ),
                                                  child: _buildTabOptionsButton(
                                                    context,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          );
                                          if (chrome == null) return tabBar;
                                          return FluentChromeSurface(
                                            key: const ValueKey<String>(
                                              'fluent-global-toolbar',
                                            ),
                                            tint: chrome.chromeTint,
                                            tintAlpha: chrome.toolbarTintAlpha,
                                            blurSigma: chrome.chromeBlur,
                                            borderRadius: FluentSurfaceTokens
                                                .toolbarRadius,
                                            child: tabBar,
                                          );
                                        },
                                      ),
                                    )
                                  : null, // No AppBar for mobile interface
                              drawer: !_isDrawerPinned
                                  ? CBDrawer(
                                      context,
                                      activeTabId: state.activeTabId,
                                      isPinned: _isDrawerPinned,
                                      onPinStateChanged: (isPinned) {
                                        _toggleDrawerPin();
                                      },
                                    )
                                  : null,
                              body: Row(
                                key: const ValueKey<String>(
                                  'tab-screen-content-block',
                                ),
                                children: [
                                  // Pinned drawer (if enabled)
                                  if (_isDrawerPinned)
                                    SizedBox(
                                      width:
                                          _useFluentDesktopShell &&
                                              FluentSurfaceTokens.isMacOS
                                          ? FluentSurfaceTokens.drawerWidth
                                          : 280,
                                      child: CBDrawer(
                                        context,
                                        activeTabId: state.activeTabId,
                                        isPinned: _isDrawerPinned,
                                        onPinStateChanged: (isPinned) {
                                          _toggleDrawerPin();
                                        },
                                      ),
                                    ),
                                  // Main content area with subtle container styling
                                  Expanded(
                                    child: _buildContent(
                                      context,
                                      state,
                                      isTablet,
                                    ),
                                  ),
                                ],
                              ),
                              floatingActionButton: state.tabs.isEmpty
                                  ? _buildEmptyTabAction(context, theme)
                                  : null,
                            ), // Scaffold
                          ), // Listener
                        ); // PopScope
                      }, // builder function
                    ), // Builder
                  ), // FocusScope
                ), // Actions
              ); // Shortcuts
            }, // BlocBuilder builder function
          ), // BlocBuilder
        ), // BlocListener
      ), // BlocProvider
    ); // AiPanelScope
  }

  // Phương thức mới để xây dựng nội dung dựa trên loại thiết bị
  Widget _buildContent(
    BuildContext context,
    TabManagerState state,
    bool isTablet,
  ) {
    // Giao diện cho tablet sử dụng UI hiện tại
    if (isTablet) {
      if (state.tabs.isEmpty) {
        return const HomeScreen(
          tabId: 'home', // Use a special ID for home screen
        );
      }
      return _buildTabContent(state);
    }
    // Giao diện cho mobile luôn sử dụng kiểu Chrome, ngay cả khi không có tab
    else {
      // On mobile, ensure we always have a home tab for navigation history.
      // Only do this after the restore check completes (_isRestoringTabs = false)
      // to avoid racing with _restoreLastOpenedTabIfNeeded and corrupting saved data.
      if (state.tabs.isEmpty && !_isRestoringTabs) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            final tabBloc = context.read<TabManagerBloc>();
            if (tabBloc.state.tabs.isEmpty) {
              tabBloc.add(
                AddTab(path: '#home', name: 'Home', switchToTab: true),
              );
            }
          }
        });
      }
      return MobileTabView(onAddNewTab: _handleAddNewTab);
    }
  }

  // ...existing code...

  void _syncTabContentCache(List<TabData> tabs) {
    final currentIds = tabs.map((tab) => tab.id).toSet();
    final liveIds = currentIds;
    _tabContentCache.removeWhere((id, _) => !liveIds.contains(id));
    // Closing a tab forgets its preview/properties pane toggles.
    if (WindowsSharedEngineScope.of(context) == null) {
      TabPaneState.retainTabs(liveIds);
    }

    // Focus scopes of closed tabs are dropped here, but only disposed after the
    // frame: their FocusScope widget is still mounted while this build runs.
    final orphanScopes = <FocusScopeNode>[];
    _tabFocusScopes.removeWhere((id, node) {
      if (currentIds.contains(id)) return false;
      orphanScopes.add(node);
      return true;
    });
    if (orphanScopes.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        for (final node in orphanScopes) {
          node.dispose();
        }
      });
    }
  }

  FocusScopeNode _focusScopeForTab(String tabId) => _tabFocusScopes.putIfAbsent(
    tabId,
    () => FocusScopeNode(debugLabel: 'TabFocusScope($tabId)'),
  );

  /// Pulls the keyboard back to the visible tab after a hidden one grabbed it
  /// (a background tab mounting a `Focus(autofocus: true)`, for instance).
  void _restoreFocusToActiveTab() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final activeTabId = context.read<TabManagerBloc>().state.activeTabId;
      if (activeTabId == null) return;
      final scope = _tabFocusScopes[activeTabId];
      if (scope == null || scope.hasFocus) return;
      scope.requestFocus();
    });
  }

  Widget _buildOrGetTabContent(TabData tab) {
    final cached = _tabContentCache[tab.id];
    if (cached != null &&
        cached.path == tab.path &&
        cached.splitPanePath == tab.splitPanePath &&
        cached.highlightedFileName == tab.highlightedFileName) {
      return cached.widget;
    }

    final widget = _createTabContent(tab);
    _tabContentCache[tab.id] = _CachedTabContent(
      path: tab.path,
      splitPanePath: tab.splitPanePath,
      highlightedFileName: tab.highlightedFileName,
      widget: widget,
    );
    return widget;
  }

  Widget _createTabContent(TabData tab) {
    final Widget content;
    if (tab.path.startsWith('#') &&
        !isDrivesPath(tab.path) &&
        !ArchivePathUtils.isArchiveBrowsePath(tab.path)) {
      content =
          SystemScreenRouter.routeSystemPath(context, tab.path, tab.id) ??
          Container();
    } else if (tab.splitPanePath != null) {
      // Split-pane mode: render two panes side-by-side.
      content = SplitPaneView(
        key: ValueKey('${tab.id}_split'),
        tabId: tab.id,
        leftPath: tab.path,
        rightPath: tab.splitPanePath!,
        highlightedFileName: tab.highlightedFileName,
      );
    } else {
      content = TabbedFolderListScreen(
        key: ValueKey(tab.id),
        path: tab.path,
        tabId: tab.id,
        highlightedFileName: tab.highlightedFileName,
      );
    }

    return TabContentOverlay(
      key: ValueKey(tab.id),
      child: RepaintBoundary(key: tab.repaintBoundaryKey, child: content),
    );
  }

  Widget _buildTabSlot(
    TabData tab, {
    required bool isActive,
    required TabActivityManager? activity,
  }) {
    // A restored or background-opened desktop tab can wait for its first visit.
    // Keep visited tabs mounted for their scroll, selection and view state.
    final hasContent = _tabContentCache.containsKey(tab.id);
    final shouldMount =
        !_isDesktop ||
        isActive ||
        (activity?.isAlwaysActive(tab.id) ?? false) ||
        tab.pendingTorrentSources.isNotEmpty ||
        hasContent;
    if (!shouldMount) return SizedBox.shrink(key: ValueKey(tab.id));

    // First mount loads fresh data and has no mounted listener to resume it.
    if (!hasContent && !(activity?.isInactive(tab.id) ?? false)) {
      activity?.consumeReloadFlag(tab.id);
      ThumbnailLoader.resumeTab(tab.id);
    }
    return TabFocusGate(
      key: ValueKey('tab_focus_gate_${tab.id}'),
      node: _focusScopeForTab(tab.id),
      isActive: isActive,
      onFocusEscaped: _restoreFocusToActiveTab,
      child: TickerMode(
        enabled: !_isDesktop || isActive,
        child: _buildOrGetTabContent(tab),
      ),
    );
  }

  Widget _buildTabContent(TabManagerState state) {
    if (state.tabs.isEmpty) return Container();

    final activeTabId = state.activeTabId;
    final activeIndex = activeTabId == null
        ? 0
        : state.tabs.indexWhere((tab) => tab.id == activeTabId);

    final safeActiveIndex = activeIndex >= 0 && activeIndex < state.tabs.length
        ? activeIndex
        : 0;

    _syncTabContentCache(state.tabs);
    final activity = locator.isRegistered<TabActivityManager>()
        ? locator<TabActivityManager>()
        : null;
    final children = <Widget>[
      for (int i = 0; i < state.tabs.length; i++)
        _buildTabSlot(
          state.tabs[i],
          isActive: i == safeActiveIndex,
          activity: activity,
        ),
    ];

    final tabContent = IndexedStack(index: safeActiveIndex, children: children);

    // Keep panel's current path in sync with active tab
    final activeTab = state.tabs.isNotEmpty
        ? state.tabs[safeActiveIndex]
        : null;
    if (activeTab != null && !activeTab.path.startsWith('#')) {
      _aiPanelController.updatePath(activeTab.path);
    }

    // Evict blocs for tabs that no longer exist
    _aiPanelController.evictTabs(state.tabs.map((t) => t.id).toSet());

    // Wrap with AI side panel
    return ListenableBuilder(
      listenable: _aiPanelController,
      builder: (context, _) {
        final ownerTabId = _aiPanelController.ownerTabId;
        final showPanel =
            _aiPanelController.isOpen &&
            ownerTabId != null &&
            !(activeTab != null && isAiChatPath(activeTab.path));
        final availableWidth = MediaQuery.of(context).size.width;
        final panelWidth = _aiPanelController.clampedPanelWidthFor(
          availableWidth,
        );

        final bloc = showPanel
            ? _aiPanelController.blocForTab(
                ownerTabId,
                initialPath: _aiPanelController.currentPath,
                thinkingPhrases: [
                  AppLocalizations.of(context)!.aiThinking0,
                  AppLocalizations.of(context)!.aiThinking1,
                  AppLocalizations.of(context)!.aiThinking2,
                  AppLocalizations.of(context)!.aiThinking3,
                ],
                waitingApproval: AppLocalizations.of(
                  context,
                )!.aiWaitingApproval,
                runningToolTemplate: AppLocalizations.of(
                  context,
                )!.aiRunningTool('{}'),
              )
            : null;

        return Row(
          children: [
            Expanded(child: tabContent),
            CbPanelReveal(
              visible: showPanel,
              reserveWidth: true,
              hiddenOffset: const Offset(0.08, 0),
              alignment: Alignment.centerRight,
              child: bloc == null
                  ? null
                  : AiSidePanel(
                      key: ValueKey(ownerTabId),
                      bloc: bloc,
                      width: panelWidth,
                      onWidthChanged: (width) =>
                          _aiPanelController.updatePanelWidth(
                            width,
                            availableWidth: availableWidth,
                          ),
                      onWidthChangeEnd: () => _aiPanelController
                          .commitPanelWidth(availableWidth: availableWidth),
                      onClose: () => _aiPanelController.close(),
                    ),
            ),
          ],
        );
      },
    );
  }

  void _handleNewWindow() {
    if (!_isDesktop || !mounted) return;
    unawaited(HapticFeedback.mediumImpact());
    final tabs = [WindowTabPayload(path: '#home', name: context.tr.homeTab)];
    // An idle window may have no upcoming frame to run a post-frame callback.
    unawaited(locator<DesktopWindowingService>().openNewWindow(tabs: tabs));
  }

  void _handleAddNewTab() {
    // Always create new tab with home page
    if (mounted) {
      context.read<TabManagerBloc>().add(
        AddTab(path: '#home', name: context.tr.homeTab),
      );
    }
  }

  /// Toggles split-pane view for the currently active tab.
  /// If the tab is already split, closes the split. Otherwise opens the right
  /// pane with the same path as the left pane.
  void _handleToggleSplitView() {
    if (!_isDesktop || !mounted) return;
    final bloc = context.read<TabManagerBloc>();
    final activeTab = bloc.state.activeTab;
    if (activeTab == null) return;

    if (activeTab.splitPanePath != null) {
      bloc.add(CloseSplitPane(tabId: activeTab.id));
    } else {
      bloc.add(OpenSplitPane(tabId: activeTab.id, path: activeTab.path));
    }
  }

  WindowTabPayload _toWindowTabPayload(TabData tab) =>
      TabWindowTransfer.capture(tab);

  _ResolvedTabMoveSelection _resolveTabMoveSelection(String triggerTabId) {
    final bloc = context.read<TabManagerBloc>();
    final state = bloc.state;
    final selected = state.selectedTabIds;
    final useSelection = selected.isNotEmpty && selected.contains(triggerTabId);
    final requestedIds = useSelection ? selected : <String>{triggerTabId};

    final tabs = state.tabs
        .where((tab) => requestedIds.contains(tab.id))
        .toList(growable: false);

    if (tabs.isEmpty) {
      return _ResolvedTabMoveSelection(
        tabIds: <String>[triggerTabId],
        payloads: <WindowTabPayload>[],
      );
    }

    return _ResolvedTabMoveSelection(
      tabIds: tabs.map((tab) => tab.id).toList(growable: false),
      payloads: tabs.map(_toWindowTabPayload).toList(growable: false),
    );
  }

  void _removeWindowDropOverlay() {
    _windowDropOverlay.remove();
  }

  Future<void> _showWindowDropOverlay(
    BuildContext context,
    DesktopTabDragData dragged,
  ) async {
    if (!_isDesktop) return;

    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    final moveSelection = _resolveTabMoveSelection(dragged.tabId);
    final moveCount = moveSelection.tabIds.length;
    final svc = locator<DesktopWindowingService>();

    await _windowDropOverlay.show(
      overlay: overlay,
      load: svc.listOtherWindows,
      builder: (ctx, others) {
        final theme = Theme.of(ctx);
        final isDarkMode = theme.brightness == Brightness.dark;
        final bg = isDarkMode
            ? Colors.black.withAlpha((0.72 * 255).round())
            : Colors.white.withAlpha((0.94 * 255).round());

        Widget buildTarget({
          required Widget child,
          required Future<void> Function(DesktopTabDragData) onAccept,
        }) {
          return DragTarget<DesktopTabDragData>(
            onWillAcceptWithDetails: (_) => true,
            onAcceptWithDetails: (details) async {
              _removeWindowDropOverlay();
              await onAccept(details.data);
            },
            builder: (context, candidateData, rejectedData) {
              final hovered = candidateData.isNotEmpty;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: hovered
                      ? theme.colorScheme.primary.withAlpha(
                          (0.12 * 255).round(),
                        )
                      : (isDarkMode
                            ? Colors.white.withAlpha((0.06 * 255).round())
                            : Colors.black.withAlpha((0.04 * 255).round())),
                  borderRadius: BorderRadius.circular(16.0),
                ),
                child: child,
              );
            },
          );
        }

        return Positioned.fill(
          child: Material(
            color: Colors.black.withAlpha((0.05 * 255).round()),
            child: Align(
              alignment: Alignment.topCenter,
              child: Container(
                margin: const EdgeInsets.only(top: 56),
                width: 520,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: const [],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      ctx.tr.moveTabToWindow,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      (dragged.tab.name ?? dragged.tab.path).trim(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.textTheme.bodySmall?.color?.withValues(
                          alpha: 0.75,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    buildTarget(
                      child: Row(
                        children: [
                          const Icon(
                            PhosphorIconsLight.arrowSquareOut,
                            size: 18,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              moveCount > 1
                                  ? '${ctx.tr.moveTabToNewWindow} ($moveCount)'
                                  : ctx.tr.moveTabToNewWindow,
                            ),
                          ),
                        ],
                      ),
                      onAccept: (d) async {
                        final tabs = moveSelection.payloads.isNotEmpty
                            ? moveSelection.payloads
                            : <WindowTabPayload>[d.tab];
                        final ok = await svc.openNewWindow(tabs: tabs);
                        if (!mounted) return;
                        if (ok) {
                          // ignore: use_build_context_synchronously
                          final bloc = context.read<TabManagerBloc>();
                          for (final id in moveSelection.tabIds) {
                            bloc.add(CloseTab(id, rememberForReopen: false));
                          }
                        }
                      },
                    ),
                    const SizedBox(height: 10),
                    if (others.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8.0),
                        child: Text(
                          ctx.tr.noOtherWindows,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.textTheme.bodyMedium?.color
                                ?.withValues(alpha: 0.75),
                          ),
                        ),
                      )
                    else
                      ...others.map((w) {
                        return Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: buildTarget(
                            child: Row(
                              children: [
                                const Icon(
                                  PhosphorIconsLight.appWindow,
                                  size: 18,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    w.title,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Text(
                                  '${w.tabCount}',
                                  style: theme.textTheme.labelMedium,
                                ),
                              ],
                            ),
                            onAccept: (d) async {
                              final tabs = moveSelection.payloads.isNotEmpty
                                  ? moveSelection.payloads
                                  : <WindowTabPayload>[d.tab];
                              final ok = await svc.sendTabsToWindow(w, tabs);
                              if (!mounted) return;
                              if (ok) {
                                // ignore: use_build_context_synchronously
                                final bloc = context.read<TabManagerBloc>();
                                for (final id in moveSelection.tabIds) {
                                  bloc.add(
                                    CloseTab(id, rememberForReopen: false),
                                  );
                                }
                              }
                            },
                          ),
                        );
                      }),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: _removeWindowDropOverlay,
                      child: Text(ctx.tr.cancel),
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

  Future<void> _handleNativeTabDrag(
    DesktopTabDragData data,
    Offset pointerPosition,
    TabDetachGeometry geometry,
  ) async {
    if (!Platform.isWindows) return;

    final tabBloc = context.read<TabManagerBloc>();
    // Capture only when the drag leaves the strip. Building the tab bar must
    // not serialize/compress loaded galleries, and its earlier data may predate
    // the mounted screen or its latest search/scroll state.
    final moveSelection = _resolveTabMoveSelection(data.tabId);
    final payloads = moveSelection.payloads;
    final tabs = payloads.isNotEmpty ? payloads : <WindowTabPayload>[data.tab];

    if (tabBloc.state.tabs.length <= 1) {
      // As in Chrome, dragging a window's only tab drags the window, and
      // releasing it on another window's tab strip moves the tab there. With
      // no such window, the system move loop keeps Aero Snap.
      final dragging = await WindowsNativeTabDragDropService.startTabWindowDrag(
        mergeTabs: tabs,
        anchor: geometry.windowAnchor,
        requireMergeTarget: true,
      );
      if (!dragging) await windowManager.startDragging();
      return;
    }

    final svc = locator<DesktopWindowingService>();

    // The preview appears and follows the cursor at once, from this process;
    // the tabs stay here until the drop decides where they go.
    final tearOff = await WindowsNativeTabDragDropService.startTabTearOff(
      tabs: tabs,
      geometry: geometry,
      windowSize: kTearOffWindowSize,
      bodyColor: Theme.of(context).scaffoldBackgroundColor,
      includeContent: tabBloc.state.activeTabId == data.tabId,
    );
    if (tearOff == null) {
      final opened = await svc.openNewWindow(
        tabs: tabs,
        sourcePointerPosition: pointerPosition,
        dragAnchor: geometry.windowAnchor,
        startDragging: true,
      );
      if (!mounted || !opened) return;
      for (final id in moveSelection.tabIds) {
        tabBloc.add(CloseTab(id, rememberForReopen: false));
      }
      return;
    }

    // Meanwhile a spare window loads the tabs, hidden, ready for the drop,
    // and the preview learns which window to hand over to.
    var dragEnded = false;
    final prepared = svc.prepareTearOffWindow(tabs).then((window) async {
      final handle = window?.windowHandle;
      if (handle != null && !dragEnded) await tearOff.handTo(handle);
      return window;
    });
    void discardPrepared() => unawaited(
      prepared.then((prepared) async {
        if (prepared != null) await svc.discardPreparedWindow(prepared.window);
      }),
    );
    void closeMovedTabs() {
      if (tabBloc.isClosed) return;
      for (final id in moveSelection.tabIds) {
        tabBloc.add(CloseTab(id, rememberForReopen: false));
      }
    }

    final result = await tearOff.result;
    dragEnded = true;
    switch (result.outcome) {
      case TabTearOffOutcome.revealed:
        closeMovedTabs();
      case TabTearOffOutcome.merged:
        discardPrepared();
        closeMovedTabs();
      case TabTearOffOutcome.canceled:
        discardPrepared();
      case TabTearOffOutcome.returned:
        discardPrepared();
        _moveTabToDropGap(tabBloc, data.tabId, result.dropPosition);
      case TabTearOffOutcome.detached:
        // Released before the spare was ready to take over natively.
        final window = await prepared;
        var opened =
            window != null &&
            await svc.revealPreparedWindow(window.window, result.windowOrigin);
        try {
          if (!opened) {
            opened = await svc.openNewWindow(
              tabs: tabs,
              clientOrigin: result.windowOrigin,
            );
          }
          if (opened) closeMovedTabs();
        } finally {
          await tearOff.end();
        }
    }
  }

  /// A tab dragged out and back onto this strip lands in the gap it opened.
  void _moveTabToDropGap(
    TabManagerBloc tabBloc,
    String tabId,
    Offset dropPosition,
  ) {
    final insert = WindowsNativeTabDragDropService.externalTabDrop
        .insertIndexAt(dropPosition);
    final tabs = tabBloc.state.tabs;
    final from = tabs.indexWhere((t) => t.id == tabId);
    if (insert == null || from < 0) return;
    final to = (insert > from ? insert - 1 : insert).clamp(0, tabs.length - 1);
    if (to != from) tabBloc.add(ReorderTab(fromIndex: from, toIndex: to));
  }

  Future<DesktopWindowInfo?> _pickTargetWindow(BuildContext context) async {
    final svc = locator<DesktopWindowingService>();
    final others = await svc.listOtherWindows();
    if (!mounted) return null;

    if (others.isEmpty) {
      // ignore: use_build_context_synchronously
      AppToast.warning(context, context.tr.noOtherWindows);
      return null;
    }

    return RouteUtils.showAcrylicDialog<DesktopWindowInfo>(
      // ignore: use_build_context_synchronously
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Text(context.tr.selectWindow),
          content: SizedBox(
            width: 420,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: others.length,
              itemBuilder: (context, index) {
                final w = others[index];
                final subtitle =
                    '${context.tr.openTabs}: ${w.tabCount} • ${w.windowId.substring(0, 8)}';
                return ListTile(
                  title: Text(w.title),
                  subtitle: Text(subtitle),
                  onTap: () => Navigator.of(ctx).pop(w),
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(null),
              child: Text(context.tr.cancel),
            ),
          ],
        );
      },
    );
  }

  Future<void> _mergeWindowIntoThis(BuildContext context) async {
    final svc = locator<DesktopWindowingService>();
    final target = await _pickTargetWindow(context);
    if (target == null || !mounted) return;

    final incomingTabs = await svc.requestTabsFromWindow(target);
    if (!mounted) return;

    if (incomingTabs.isEmpty) {
      // ignore: use_build_context_synchronously
      AppToast.warning(context, context.tr.noTabsOpen);
      return;
    }

    // ignore: use_build_context_synchronously
    final bloc = context.read<TabManagerBloc>();
    for (int i = 0; i < incomingTabs.length; i++) {
      final t = incomingTabs[i];
      bloc.add(
        AddTab(
          path: t.path,
          name: t.name,
          switchToTab: i == incomingTabs.length - 1,
          highlightedFileName: t.highlightedFileName,
          windowPayload: t,
        ),
      );
    }

    await svc.requestCloseWindow(target);
  }

  Future<void> _showDesktopTabContextMenu({
    required BuildContext context,
    required TabData tab,
    required Offset globalPosition,
  }) async {
    if (!_isDesktop) return;

    final moveSelection = _resolveTabMoveSelection(tab.id);
    final selectionCount = moveSelection.tabIds.length;

    final moveToNewWindowLabel = selectionCount > 1
        ? '${context.tr.moveTabToNewWindow} ($selectionCount)'
        : context.tr.moveTabToNewWindow;
    final moveToWindowLabel = selectionCount > 1
        ? '${context.tr.moveTabToWindow} ($selectionCount)'
        : context.tr.moveTabToWindow;
    final closeTabLabel = selectionCount > 1
        ? '${context.tr.closeTab} ($selectionCount)'
        : context.tr.closeTab;

    // Mark-as-inactive is offered only when the activity manager is available,
    // the tab is not the focused/active one, and the tab is not already
    // inactive. Multi-tab selection is treated as a single-tab action: the
    // operation only applies to the right-clicked tab.
    final activityManager = locator.isRegistered<TabActivityManager>()
        ? locator<TabActivityManager>()
        : null;
    final isAlwaysActive =
        activityManager != null && activityManager.isAlwaysActive(tab.id);
    final canMarkInactive =
        activityManager != null &&
        !isAlwaysActive &&
        !activityManager.isInactive(tab.id) &&
        activityManager.stateOf(tab.id) != TabActivityState.focused &&
        // Defensive: also refuse the currently active tab even if the
        // activity manager has not seen a focus event yet.
        context.read<TabManagerBloc>().state.activeTabId != tab.id;

    final canToggleAlwaysActive = activityManager != null;
    final alwaysActiveLabel = isAlwaysActive
        ? context.tr.allowTabAutoSuspend
        : context.tr.keepTabAlwaysActive;

    // "Close other tabs" only makes sense when there is at least one other
    // tab to close.
    final tabsCount = context.read<TabManagerBloc>().state.tabs.length;
    final canCloseOthers = tabsCount > 1;

    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    final size = overlay?.size ?? const Size(1, 1);
    final pos = RelativeRect.fromLTRB(
      globalPosition.dx,
      globalPosition.dy,
      size.width - globalPosition.dx,
      size.height - globalPosition.dy,
    );

    final action = await showMenu<_DesktopTabAction>(
      popUpAnimationStyle: CbPopoverTransition.menuStyleOf(context),
      context: context,
      position: pos,
      items: [
        PopupMenuItem(
          value: _DesktopTabAction.moveToNewWindow,
          child: Text(moveToNewWindowLabel),
        ),
        PopupMenuItem(
          value: _DesktopTabAction.moveToWindow,
          child: Text(moveToWindowLabel),
        ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: _DesktopTabAction.markInactive,
          enabled: canMarkInactive,
          child: Text(context.tr.markTabInactive),
        ),
        PopupMenuItem(
          value: _DesktopTabAction.toggleAlwaysActive,
          enabled: canToggleAlwaysActive,
          child: Text(alwaysActiveLabel),
        ),
        PopupMenuItem(
          value: _DesktopTabAction.closeOtherTabs,
          enabled: canCloseOthers,
          child: Text(context.tr.closeOtherTabs),
        ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: _DesktopTabAction.closeTab,
          child: Text(closeTabLabel),
        ),
      ],
    );

    if (action == null || !mounted) return;

    // ignore: use_build_context_synchronously
    final bloc = context.read<TabManagerBloc>();
    final svc = locator<DesktopWindowingService>();
    final payloads = moveSelection.payloads.isNotEmpty
        ? moveSelection.payloads
        : <WindowTabPayload>[_toWindowTabPayload(tab)];
    final tabIdsToMove = moveSelection.tabIds.isNotEmpty
        ? moveSelection.tabIds
        : <String>[tab.id];

    switch (action) {
      case _DesktopTabAction.moveToNewWindow:
        {
          final ok = await svc.openNewWindow(tabs: payloads);
          if (!mounted) return;
          if (ok) {
            for (final id in tabIdsToMove) {
              bloc.add(CloseTab(id, rememberForReopen: false));
            }
          }
          return;
        }
      case _DesktopTabAction.moveToWindow:
        {
          // The menu above was awaited, so re-check this context before handing
          // it to another dialog.
          if (!context.mounted) return;

          final target = await _pickTargetWindow(context);
          if (target == null || !mounted) return;

          final ok = await svc.sendTabsToWindow(target, payloads);
          if (!mounted) return;
          if (ok) {
            for (final id in tabIdsToMove) {
              bloc.add(CloseTab(id, rememberForReopen: false));
            }
          }
          return;
        }
      case _DesktopTabAction.markInactive:
        {
          activityManager?.markInactive(tab.id);
          return;
        }
      case _DesktopTabAction.toggleAlwaysActive:
        {
          if (activityManager == null) return;
          final pinned = activityManager.isAlwaysActive(tab.id);
          setState(() => activityManager.setAlwaysActive(tab.id, !pinned));
          return;
        }
      case _DesktopTabAction.closeOtherTabs:
        {
          bloc.add(CloseOtherTabs(tab.id));
          return;
        }
      case _DesktopTabAction.closeTab:
        for (final id in tabIdsToMove) {
          bloc.add(CloseTab(id));
        }
        return;
    }
  }

  /// Helper method to get display name for storage path
  static String _getStorageDisplayName(String path) {
    if (path.isEmpty || isDrivesPath(path)) return 'Drives';

    // For Android, try to extract meaningful name
    if (Platform.isAndroid) {
      if (path.contains('/storage/emulated/0')) {
        return 'Internal Storage';
      } else if (path.contains('/storage/')) {
        // Extract UUID or storage identifier
        final parts = path.split('/');
        if (parts.length >= 3) {
          final storageId = parts[2];
          if (storageId.isNotEmpty && storageId != 'emulated') {
            return 'Storage $storageId';
          }
        }
      }
    }

    // For iOS or other cases, use the last part of the path
    final parts = path.split('/');
    final lastPart = parts.lastWhere(
      (part) => part.isNotEmpty,
      orElse: () => '',
    );
    return lastPart.isEmpty ? 'Root' : lastPart;
  }

  void _showTabOptions(BuildContext context) {
    final theme = Theme.of(context);
    final isDarkMode = theme.brightness == Brightness.dark;
    final backgroundColor = isDarkMode
        ? theme.colorScheme.surface
        : theme.colorScheme.surface;
    final textColor = isDarkMode
        ? theme.textTheme.bodyMedium?.color
        : theme.textTheme.bodyMedium?.color;

    RouteUtils.showAcrylicDialog(
      context: context,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        elevation: 0,
        backgroundColor: backgroundColor,
        child: Container(
          width: 320,
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Dialog title
              Padding(
                padding: const EdgeInsets.only(left: 20, right: 20, bottom: 16),
                child: Row(
                  children: [
                    Text(
                      context.tr.tabManager,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: textColor,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: Icon(
                        PhosphorIconsLight.x,
                        size: 20,
                        color: textColor?.withValues(alpha: 0.7),
                      ),
                      onPressed: () => RouteUtils.safePopDialog(context),
                      iconSize: 20,
                      style: IconButton.styleFrom(
                        backgroundColor: isDarkMode
                            ? Colors.white.withValues(alpha: 0.05)
                            : Colors.black.withValues(alpha: 0.05),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16.0),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Option items
              _buildOptionItem(
                context,
                icon: PhosphorIconsLight.plusCircle,
                text: context.tr.addNewTab,
                onTap: () {
                  RouteUtils.safePopDialog(context);
                  _handleAddNewTab();
                },
              ),
              _buildOptionItem(
                context,
                icon: PhosphorIconsLight.x,
                text: context.tr.closeTab,
                onTap: () {
                  RouteUtils.safePopDialog(context);
                  _handleCloseCurrentTab();
                },
              ),
              // Removed SMB Network and Network browsing entries.
              // Add 'Close all tabs' option
              _buildOptionItem(
                context,
                icon: PhosphorIconsLight.xCircle,
                text: context.tr.closeAllTabs,
                onTap: () {
                  RouteUtils.safePopDialog(context);
                  _handleCloseAllTabs();
                },
              ),
              if (_isDesktop)
                _buildOptionItem(
                  context,
                  icon: PhosphorIconsLight.appWindow,
                  text: context.tr.newWindow,
                  onTap: () async {
                    RouteUtils.safePopDialog(context);
                    await locator<DesktopWindowingService>().openNewWindow();
                  },
                ),
              if (_isDesktop)
                _buildOptionItem(
                  context,
                  icon: PhosphorIconsLight.gitMerge,
                  text: context.tr.mergeWindowIntoThis,
                  onTap: () async {
                    RouteUtils.safePopDialog(context);
                    await _mergeWindowIntoThis(context);
                  },
                ),
              _buildOptionItem(
                context,
                icon: PhosphorIconsLight.gear,
                text: context.tr.settings,
                onTap: () {
                  RouteUtils.safePopDialog(context);
                  final tabBloc = BlocProvider.of<TabManagerBloc>(context);
                  final existingTab = tabBloc.state.tabs.firstWhere(
                    (tab) => tab.path == kSettingsPath,
                    orElse: () => TabData(id: '', name: '', path: ''),
                  );
                  if (existingTab.id.isNotEmpty) {
                    tabBloc.add(SwitchToTab(existingTab.id));
                  } else {
                    tabBloc.add(
                      AddTab(
                        path: kSettingsPath,
                        name: context.tr.settings,
                        switchToTab: true,
                      ),
                    );
                  }
                },
              ),
              // Native Streaming Test removed - using the shared media_kit backend now
            ],
          ),
        ),
      ),
    );
  }

  // Close all open tabs
  void _handleCloseAllTabs() {
    try {
      final state = context.read<TabManagerBloc>().state;
      final tabs = List.of(state.tabs);
      for (final tab in tabs) {
        context.read<TabManagerBloc>().add(CloseTab(tab.id));
      }
    } catch (e) {
      debugPrint('Error closing all tabs: $e');
    }
  }

  // Helper method to build menu options
  Widget _buildOptionItem(
    BuildContext context, {
    required IconData icon,
    required String text,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final isDarkMode = theme.brightness == Brightness.dark;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16.0),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: isDarkMode
                    ? theme.colorScheme.primary.withValues(alpha: 0.1)
                    : theme.colorScheme.primary.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(16.0),
              ),
              child: Icon(icon, size: 18, color: theme.colorScheme.primary),
            ),
            const SizedBox(width: 16),
            Text(
              text,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: theme.textTheme.bodyLarge?.color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ...existing code...
}

enum _DesktopTabAction {
  moveToNewWindow,
  moveToWindow,
  markInactive,
  toggleAlwaysActive,
  closeOtherTabs,
  closeTab,
}

class _CachedTabContent {
  final String path;
  final String? splitPanePath;
  final String? highlightedFileName;
  final Widget widget;

  const _CachedTabContent({
    required this.path,
    required this.widget,
    this.splitPanePath,
    this.highlightedFileName,
  });
}

class _ResolvedTabMoveSelection {
  final List<String> tabIds;
  final List<WindowTabPayload> payloads;

  const _ResolvedTabMoveSelection({
    required this.tabIds,
    required this.payloads,
  });
}
