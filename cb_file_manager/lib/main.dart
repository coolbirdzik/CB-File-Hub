import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'dart:async';
import 'dart:io';
import 'package:cb_file_manager/ui/components/common/file_browser_options_scope.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_windows/shared_preferences_windows.dart';

import 'ui/tab_manager/core/tab_main_screen.dart';
import 'helpers/tags/tag_manager.dart';
import 'helpers/tags/tag_color_manager.dart';
import 'helpers/tags/tag_hierarchy_manager.dart';
import 'package:window_manager/window_manager.dart';
import 'ui/components/video/pip_window/desktop_pip_window.dart';
import 'helpers/core/user_preferences.dart';
import 'helpers/media/folder_thumbnail_service.dart';
import 'helpers/media/video_thumbnail_helper.dart';
import 'helpers/ui/frame_timing_optimizer.dart';
import 'helpers/tags/batch_tag_manager.dart';
import 'models/database/database_manager.dart';
import 'models/database/sqlite_database_provider.dart';
import 'services/network_credentials_service.dart';
import 'services/preferences/windows_preferences_store.dart';
import 'services/torrent/torrent_service.dart';
import 'services/torrent/torrent_background_receiver.dart';
import 'services/torrent/torrent_launch_request.dart';
import 'services/windowing/desktop_windowing_service.dart';
import 'providers/theme_provider.dart';
import 'config/theme_config.dart';
import 'config/fluent_theme_config.dart';
import 'config/design_system_config.dart';
import 'design_system/cb_font_licenses.dart';
import 'design_system/desktop_acrylic_theme_bridge.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalMaterialLocalizations, GlobalCupertinoLocalizations;
import 'config/language_controller.dart';
import 'config/languages/app_localizations_delegate.dart';
import 'config/languages/current_localizations.dart';
import 'services/streaming_service_manager.dart';
import 'ui/utils/safe_navigation_wrapper.dart';
import 'ui/utils/desktop_acrylic_backdrop.dart';
import 'ui/utils/app_busy_cursor.dart';
import 'ui/utils/legacy_material_bridge.dart';
import 'core/service_locator.dart';
import 'e2e/cb_e2e_config.dart';
import 'services/app_update/app_update_models.dart';
import 'services/app_update/app_update_service.dart';
import 'services/pc_link/pc_link_host.dart';
import 'services/media/subtitle_batch/subtitle_batch_queue.dart';
import 'ui/components/app_update/app_update_dialog.dart';
import 'ui/components/common/app_toast.dart';
import 'config/languages/app_localizations.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:cb_file_manager/services/album_service.dart';
import 'package:cb_file_manager/services/quest/link_vr_panel.dart';
import 'package:cb_file_manager/services/quest/quest_platform.dart';
import 'package:cb_file_manager/ui/screens/folder_list/folder_display_preferences.dart';
import 'package:cb_file_manager/ui/screens/media_gallery/video_player_full_screen.dart';
import 'package:cb_file_manager/ui/screens/media_gallery/video_window_app.dart';
import 'package:cb_file_manager/ui/controllers/archive_navigation.dart';
import 'package:cb_file_manager/ui/utils/file_type_utils.dart';
import 'package:cb_file_manager/helpers/files/external_app_helper.dart';
import 'services/windowing/window_startup_payload.dart';
import 'services/desktop_integration/folder_launch_request.dart';
import 'services/desktop_integration/windows_folder_elevation.dart';
import 'services/desktop_integration/folder_open_bridge.dart';
import 'services/windowing/windows_engine_host.dart';
import 'services/windowing/windows_tab_window_launch.dart';
import 'services/windowing/windows_shared_engine_windows.dart';
import 'services/windowing/engine_window_lifetime.dart';
import 'services/local_ai/local_model_downloads.dart';
import 'ui/controllers/operation_progress_controller.dart';
import 'services/windowing/video_window_service.dart';
import 'services/windowing/windows_native_tab_drag_drop_service.dart';
import 'services/windowing/window_acrylic_service.dart';
import 'ui/screens/progress_window/progress_window_screen.dart';
import 'ui/screens/torrent/torrent_options_window_app.dart';
import 'services/windowing/torrent_options_window_service.dart';
import 'dev/dev_overlay.dart';

// Permission explainer is pushed from TabMainScreen; no direct import needed here

// Global access to test the video thumbnail screen (for development)
// ignore: prefer_final_top_level_variables — must be reassignable in E2E to
// avoid "Duplicate GlobalKey" when runCbFileApp() calls runApp() multiple times
// in the same process (each testWidgets block re-enters runCbFileApp).
GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

// Dart-side log noise to drop. This only intercepts `print` calls made inside
// the zone installed in [main]; it cannot touch engine output.
//
// Note for future maintainers: this list used to carry 'accessibility_bridge.cc',
// 'Failed to update ui::AXTree' and 'Nodes left pending'. Those lines are emitted
// by FML_LOG in the C++ engine (shell/platform/common/accessibility_bridge.cc)
// straight to the process stderr, so they never pass through a Dart print zone
// and listing them here did nothing. The AXTree flood is instead reduced at the
// source by keeping the file/folder item semantics tree stable — see
// `excludeFromSemantics` in ui/components/common/optimized_interaction_handler.dart
// and the unconditional selection indicators in
// ui/screens/folder_list/components/{file,folder}_item.dart.
const List<String> _debugLogSuppressList = <String>[];

/// Launch file path from OS (e.g. double-click when app is default for video)
List<String> _launchPaths = [];

/// Takes the first desktop video passed by the OS (for example through a
/// Windows file association). That process is already the video's dedicated
/// window, so it must boot directly into [VideoWindowApp] instead of first
/// building the file-manager shell and pushing a route inside it.
String? _takeDesktopLaunchVideoPath() {
  if (!(Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
    return null;
  }

  for (var index = 0; index < _launchPaths.length; index++) {
    final candidate = _launchPaths[index].trim();
    if (candidate.isEmpty || !FileTypeUtils.isVideoFile(candidate)) continue;
    try {
      if (!File(candidate).existsSync()) continue;
    } catch (_) {
      continue;
    }
    _launchPaths.removeAt(index);
    return candidate;
  }
  return null;
}

void _handleLaunchFiles() {
  if (_launchPaths.isEmpty) return;
  final p = _launchPaths.removeAt(0);
  if (p.isEmpty) return;
  try {
    final f = File(p);
    if (!f.existsSync()) return;
    final ctx = navigatorKey.currentContext;
    if (FileTypeUtils.isVideoFile(p)) {
      navigatorKey.currentState?.push(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => VideoPlayerFullScreen(file: f),
        ),
      );
    } else if (FileTypeUtils.isArchiveFile(p) && ctx != null) {
      ArchiveNavigation.openBrowse(ctx, archiveFilePath: p);
    }
  } catch (_) {}
}

/// On Android: open video from launch intent (Open with / default app).
Future<void> _handleAndroidLaunchVideo() async {
  if (!Platform.isAndroid) return;
  try {
    final m = await ExternalAppHelper.getLaunchVideoPath();
    final path = m['path'] ?? '';
    final contentUri = m['contentUri'] ?? '';
    if (path.isEmpty && contentUri.isEmpty) return;
    navigatorKey.currentState?.push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => path.isNotEmpty
            ? VideoPlayerFullScreen(file: File(path))
            : VideoPlayerFullScreen(contentUri: contentUri),
      ),
    );
  } catch (_) {}
}

bool _shouldSuppressLog(String message) {
  for (final token in _debugLogSuppressList) {
    if (message.contains(token)) {
      return true;
    }
  }
  return false;
}

Future<bool> _resolveInitialNativeBackdropDarkMode() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final storedTheme = prefs.getString('app_theme')?.trim().toLowerCase();
    if (storedTheme == AppThemeType.dark.name || storedTheme == 'amoled') {
      return true;
    }
    if (storedTheme == AppThemeType.light.name ||
        storedTheme == 'blue' ||
        storedTheme == 'green' ||
        storedTheme == 'purple' ||
        storedTheme == 'orange') {
      return false;
    }
  } catch (_) {}

  return WidgetsBinding.instance.platformDispatcher.platformBrightness ==
      Brightness.dark;
}

void main(List<String> args) {
  _launchPaths = List.from(args);
  // Started from Meta Horizon Link's app list (windows/runner/main.cpp).
  if (_launchPaths.remove(LinkVrPanel.enterVrArgument)) {
    LinkVrPanel.instance.requestEnter();
  }
  runZonedGuarded(
    () async {
      await runCbFileApp();
    },
    (error, stackTrace) {
      debugPrint('Error during app initialization: $error');
      debugPrint('$stackTrace');
      // Keep uncaught Dart errors available after the debug console/window
      // disappears. Native crashes still rely on Windows Error Reporting.
      try {
        final log = File(
          '${Directory.systemTemp.path}/cb-file-hub-uncaught.log',
        );
        final mode = log.existsSync() && log.lengthSync() > 256 * 1024
            ? FileMode.write
            : FileMode.append;
        log.writeAsStringSync(
          '${DateTime.now().toIso8601String()} pid=$pid $error\n$stackTrace\n',
          mode: mode,
        );
      } catch (_) {}
    },
    zoneSpecification: ZoneSpecification(
      print: (self, parent, zone, line) {
        if (!_shouldSuppressLog(line)) {
          parent.print(zone, line);
        }
      },
    ),
  );
}

/// Shared entry for production [main] and for `integration_test` (with `--dart-define=CB_E2E=true`).
Future<void> runCbFileApp() async {
  final startupStopwatch = Stopwatch()..start();
  final sharedWindowCount = kCbE2E
      ? 0
      : WindowsSharedEngineWindows.enableBeforeBinding();
  WidgetsFlutterBinding.ensureInitialized();
  await WindowsEngineHost.initialize();
  WindowsEngineHost.beforeProcessExit =
      SqliteDatabaseProvider.closeSharedDatabase;

  // Engines and external app instances have separate preference caches. Merge
  // writes under a file lock so one cannot revert another's newer settings.
  if (SharedPreferencesStorePlatform.instance is SharedPreferencesWindows) {
    SharedPreferencesStorePlatform.instance = WindowsPreferencesStore();
  }

  // Bundled Inter / JetBrains Mono are OFL-licensed; the licence has to ship
  // with them. Lazy — the text is only read if the user opens the licence page.
  registerCbFontLicenses();

  // E2E serialization: block until the previous test's teardown is complete.
  // This prevents DirectoryWatcherService from racing against _deleteDirectorySafe().
  if (kCbE2E) {
    await CbE2EConfig.acquireE2ESemaphore();
    try {
      // Reset HardwareKeyboard state between tests.
      // When test A calls sendKeyUpEvent(ctrlLeft) but ctrlLeft was never pressed
      // by the current test, HardwareKeyboard throws an assertion:
      // "A KeyUpEvent is dispatched, but the state shows that the physical key is not pressed."
      // This can happen when the previous test left key state stale.
      // ignore: invalid_use_of_visible_for_testing_member — explicitly intended for
      // test cleanup; prevents stale key state from previous test causing Flutter
      // assertion failures in the next test.
      // ignore: invalid_use_of_visible_for_testing_member
      HardwareKeyboard.instance.clearState(); // NOLINT
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('theme_onboarding_completed_v1', true);
    } catch (_) {}

    // Reset the global navigatorKey so the new runApp() call gets a fresh key.
    // The top-level navigatorKey is a process-wide singleton. When runApp() is
    // called again in the next testWidgets block, Flutter sees the same
    // GlobalKey<NavigatorState> instance being attached to a brand-new widget
    // tree, which triggers "Duplicate GlobalKey detected in widget tree" and
    // corrupts the Provider scope (ThemeProvider not found). Creating a new key
    // here ensures each test gets a clean navigator with no stale state.
    navigatorKey = GlobalKey<NavigatorState>();
  }
  final env = WindowsEngineHost.environment;
  if (env[WindowStartupPayload.envWindowRoleKey] ==
      TorrentOptionsWindowService.role) {
    if (WindowsEngineHost.isAvailable) {
      await WindowsEngineHost.setRole(TorrentOptionsWindowService.role);
    }
    await runTorrentOptionsWindow(env);
    return;
  }
  final WindowsTabWindowLaunch? tabWindowLaunch;
  try {
    tabWindowLaunch = await WindowsTabWindowLaunch.connect(env);
  } catch (error) {
    debugPrint('Could not receive new window startup tabs: $error');
    await WindowsEngineHost.closeOrExit(1);
    return;
  }
  final elevatedFolderPath = WindowsFolderElevation.takeStartupPath(
    _launchPaths,
  );
  final isElevatedFolderWindow = WindowsFolderElevation.isFolderWindow;
  final torrentSources = Platform.isWindows
      ? TorrentLaunchRequest.takeArguments(_launchPaths)
      : <String>[];
  final folderLaunch = elevatedFolderPath != null
      ? FolderLaunchRequest(
          [WindowTabPayload(path: elevatedFolderPath)],
          [],
          true,
        )
      : (Platform.isWindows || Platform.isMacOS || Platform.isLinux)
      ? await FolderLaunchRequest.takeArguments(_launchPaths)
      : const FolderLaunchRequest([], [], false);
  FolderOpenBridge.pendingRejections.addAll(folderLaunch.rejected);
  if (!kCbE2E &&
      !isElevatedFolderWindow &&
      folderLaunch.tabs.isNotEmpty &&
      folderLaunch.rejected.isEmpty &&
      await DesktopWindowingService().openFoldersInExistingWindow(
        folderLaunch.tabs,
      )) {
    try {
      await windowManager.ensureInitialized();
      await windowManager.destroy();
    } catch (_) {}
    exit(0);
  }
  if (!kCbE2E &&
      torrentSources.isNotEmpty &&
      await DesktopWindowingService().openTorrentSourcesInExistingWindow(
        torrentSources,
      )) {
    try {
      await windowManager.ensureInitialized();
      await windowManager.destroy();
    } catch (_) {}
    exit(0);
  }
  final isDesktopPlatform =
      Platform.isWindows || Platform.isLinux || Platform.isMacOS;
  final backgroundTorrentLaunch =
      !kCbE2E &&
      torrentSources.isNotEmpty &&
      (await SharedPreferences.getInstance()).getBool(
            'torrent.receiveInBackground',
          ) ==
          true;
  final environmentVideoPath = VideoWindowService.startupVideoPath();
  final commandLineVideoPath =
      environmentVideoPath == null && folderLaunch.tabs.isEmpty
      ? _takeDesktopLaunchVideoPath()
      : null;

  // Windows starts a new process for a file-association launch. If the player
  // already exists, hand the video to it and close this redundant process
  // before constructing another Flutter window.
  if (commandLineVideoPath != null &&
      await VideoWindowService.tryPlayInExistingWindow(commandLineVideoPath)) {
    try {
      await windowManager.ensureInitialized();
      await windowManager.destroy();
    } catch (_) {}
    exit(0);
  }

  final startupVideoPath = environmentVideoPath ?? commandLineVideoPath;
  final isDedicatedVideoWindow = startupVideoPath != null;
  final isSecondaryWindow =
      isElevatedFolderWindow ||
      env[WindowStartupPayload.envSecondaryWindowKey] == '1' ||
      isDedicatedVideoWindow;

  // Secondary processes (spare, video, progress windows) only exist once a
  // primary window has registered the associations, so skip the registry
  // rewrite there.
  if (Platform.isWindows && !isSecondaryWindow) {
    unawaited(ExternalAppHelper.ensureWindowsFileAssociations());
  }
  final startHidden = env[WindowStartupPayload.envStartHiddenKey] == '1';
  final initialWindowPositionX = double.tryParse(
    env[WindowStartupPayload.envWindowPositionXKey] ?? '',
  );
  final initialWindowPositionY = double.tryParse(
    env[WindowStartupPayload.envWindowPositionYKey] ?? '',
  );
  final initialWindowPosition =
      initialWindowPositionX != null && initialWindowPositionY != null
      ? Offset(initialWindowPositionX, initialWindowPositionY)
      : null;
  final startDraggingWindow =
      env[WindowStartupPayload.envStartDraggingKey] == '1';
  final windowRole = isDedicatedVideoWindow
      ? 'video'
      : (env[WindowStartupPayload.envWindowRoleKey] ?? 'normal').trim();
  final isPip = env['CB_PIP_MODE'] == '1';
  final isProgressWindow = windowRole == 'progress' && isDesktopPlatform;

  // Progress window must boot on a very short path to avoid waiting for
  // the main app's expensive startup work.
  if (isProgressWindow) {
    final ipcPort =
        int.tryParse(env[WindowStartupPayload.envProgressIpcPortKey] ?? '') ??
        0;
    final progressTitle =
        env[WindowStartupPayload.envProgressTitleKey] ?? 'Operation';
    final progressTotal =
        int.tryParse(env[WindowStartupPayload.envProgressTotalKey] ?? '') ?? 0;
    final progressIndeterminate =
        env[WindowStartupPayload.envProgressIndeterminateKey] == '1';

    try {
      await windowManager.ensureInitialized();
    } catch (_) {}

    final platformBrightness =
        WidgetsBinding.instance.platformDispatcher.platformBrightness;
    final isDark = platformBrightness == Brightness.dark;
    final solidBg = isDark ? const Color(0xFF1E1E1E) : const Color(0xFFF5F5F5);
    final textColor = isDark ? Colors.white : Colors.black87;
    final progressColor = isDark
        ? const Color(0xFF90CAF9)
        : const Color(0xFF1565C0);

    try {
      final progressWindowOptions = WindowOptions(
        size: const Size(360, 94),
        minimumSize: const Size(360, 94),
        maximumSize: const Size(360, 94),
        center: true,
        backgroundColor: solidBg,
        titleBarStyle: TitleBarStyle.hidden,
        windowButtonVisibility: false,
        skipTaskbar: false,
        alwaysOnTop: false,
      );
      await windowManager.waitUntilReadyToShow(progressWindowOptions, () async {
        try {
          await windowManager.setAsFrameless();
        } catch (_) {}
        await windowManager.setResizable(false);
        await windowManager.setPreventClose(false);
        try {
          await windowManager.setOpacity(1.0);
        } catch (_) {}
        await windowManager.show();
        await windowManager.focus();
      });
    } catch (_) {}

    runApp(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: isDark ? Brightness.dark : Brightness.light,
          scaffoldBackgroundColor: solidBg,
          colorScheme: isDark
              ? ColorScheme.dark(primary: progressColor, surface: solidBg)
              : ColorScheme.light(primary: progressColor, surface: solidBg),
          textTheme: TextTheme(
            titleSmall: TextStyle(color: textColor),
            titleMedium: TextStyle(color: textColor),
            bodySmall: TextStyle(
              color: isDark ? Colors.white60 : Colors.black54,
            ),
          ),
          useMaterial3: true,
        ),
        home: ProgressWindowScreen(
          ipcPort: ipcPort,
          initialTitle: progressTitle,
          initialTotal: progressTotal,
          initialIndeterminate: progressIndeterminate,
        ),
      ),
    );
    return;
  }

  final windowAcrylicService = WindowAcrylicService();
  bool startupVisibilityHeld = false;
  // Bootstrap the main window's SQLite worker early. Detached windows can
  // initialize their own worker on demand while loading their preferences.
  if (WindowsEngineHost.isAvailable &&
      WindowsEngineHost.isPrimary &&
      !isSecondaryWindow) {
    await DatabaseManager.getInstance().initialize();
  }
  final List<Future<void> Function()> deferredSecondaryInitializers = [];

  if (isDesktopPlatform) {
    try {
      await windowManager.ensureInitialized();
    } catch (_) {}

    if (Platform.isWindows &&
        (!isSecondaryWindow || (tabWindowLaunch != null && !startHidden)) &&
        !isPip &&
        !isProgressWindow &&
        !isDedicatedVideoWindow &&
        !backgroundTorrentLaunch &&
        !kCbE2E) {
      try {
        // Maximize itself can show an HWND. Hold native visibility while its
        // final bounds, backdrop and first Flutter frame are prepared.
        await WindowsNativeTabDragDropService.setStartupVisibilityHeld(true);
        startupVisibilityHeld = true;
      } catch (e) {
        debugPrint('Startup visibility guard unavailable: $e');
      }
    }

    if (!isPip && !isProgressWindow) {
      // A player spawned by VideoWindowService was already created over its
      // parent window, maximized when the parent is (windows/runner/main.cpp).
      // Centering, or waitUntilReadyToShow (which unmaximizes), would undo it.
      final isRunnerPlacedVideoWindow =
          VideoWindowService.startupPlacedByRunner();
      final windowOptions = WindowOptions(
        title: isElevatedFolderWindow
            ? 'CB File Hub (${currentL10n.adminAccess})'
            : null,
        center: initialWindowPosition == null && !isRunnerPlacedVideoWindow,
        // The player gets no acrylic backdrop (below), so paint it black like
        // its first frame rather than leaving a see-through window meanwhile.
        backgroundColor: isDedicatedVideoWindow
            ? Colors.black
            : Colors.transparent,
        titleBarStyle: TitleBarStyle.hidden,
        windowButtonVisibility: !Platform.isWindows,
        minimumSize: const Size(800, 600),
      );

      try {
        if (isRunnerPlacedVideoWindow) {
          await windowManager.setTitleBarStyle(
            windowOptions.titleBarStyle!,
            windowButtonVisibility: windowOptions.windowButtonVisibility!,
          );
          await windowManager.setMinimumSize(windowOptions.minimumSize!);
          await windowManager.setBackgroundColor(
            windowOptions.backgroundColor!,
          );
        } else if (isSecondaryWindow && tabWindowLaunch == null) {
          unawaited(windowManager.waitUntilReadyToShow(windowOptions));
        } else {
          await windowManager.waitUntilReadyToShow(windowOptions);
        }
      } catch (_) {}

      if (Platform.isWindows) {
        try {
          await WindowsNativeTabDragDropService.setNativeSystemMenuVisible(
            false,
          );
        } catch (_) {}

        if (isSecondaryWindow) {
          if (startHidden || windowRole == 'spare') {
            try {
              await windowManager.setSkipTaskbar(true);
              await windowManager.hide();
            } catch (_) {}
          } else {
            try {
              // Only waitUntilReadyToShow creates the taskbar interface this
              // uses; the runner-placed player is never hidden from it.
              if (!isRunnerPlacedVideoWindow) {
                await windowManager.setSkipTaskbar(false);
              }
              if (initialWindowPosition != null) {
                if (env[WindowsTabWindowLaunch.physicalPositionKey] == '1') {
                  await WindowsNativeTabDragDropService.placeWindowClientAt(
                    initialWindowPosition,
                  );
                } else {
                  await windowManager.setPosition(initialWindowPosition);
                }
              }
              if (!startupVisibilityHeld) {
                await windowManager.show();
                await windowManager.focus();
                await WindowsNativeTabDragDropService.forceActivateWindow();
                if (initialWindowPosition == null &&
                    !isRunnerPlacedVideoWindow) {
                  unawaited(windowManager.center());
                }
              }
            } catch (_) {}
          }
        } else {
          try {
            if (!kCbE2E && !backgroundTorrentLaunch) {
              await windowManager.maximize();
            }
            if (backgroundTorrentLaunch) {
              // The native notification exposes only a minimized taskbar button.
              await windowManager.hide();
            } else if (startupVisibilityHeld) {
              // Revealed after waitUntilFirstFrameRasterized below.
            } else if (torrentSources.isNotEmpty) {
              await DesktopWindowingService.focusTorrentWindow();
            } else {
              await windowManager.show();
              unawaited(windowManager.focus());
            }
            unawaited(windowManager.setResizable(true));
            unawaited(windowManager.setPreventClose(false));
            unawaited(windowManager.setSkipTaskbar(false));
            await WindowsNativeTabDragDropService.setNativeSystemMenuVisible(
              false,
            );
          } catch (_) {}
        }
      } else if (Platform.isMacOS && !isSecondaryWindow && !kCbE2E) {
        try {
          // Zoom to the screen's visible frame (not full screen).
          await windowManager.maximize();
        } catch (_) {}
      }
    }

    // Prepare Windows acrylic while hidden. A delay after showing leaves a
    // visible transparent/solid frame before the material is installed.
    if (!isPip &&
        !kCbE2EFast &&
        !isDedicatedVideoWindow &&
        !startupVisibilityHeld) {
      try {
        final isDarkMode = await _resolveInitialNativeBackdropDarkMode();
        if (Platform.isMacOS) {
          await Future<void>.delayed(const Duration(milliseconds: 120));
        }
        await windowAcrylicService.applyDesktopAcrylicBackground(
          isDesktopPlatform: isDesktopPlatform,
          isPipWindow: isPip,
          isDarkMode: isDarkMode,
          strength: Platform.isMacOS
              ? await ThemeProvider.readInitialMacosGlassStrength()
              : 1,
        );
      } catch (_) {}
    }
  }

  // Configure frame timing and rendering for better performance
  if (isSecondaryWindow && !isPip) {
    try {
      await FrameTimingOptimizer().initialize();
    } catch (_) {}
  } else {
    try {
      await FrameTimingOptimizer().initialize();
    } catch (_) {}
  }

  // Platform-specific optimizations. The Skia resource cache limit is set by
  // FrameTimingOptimizer.initialize() above.
  if (Platform.isAndroid || Platform.isIOS) {
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: [SystemUiOverlay.top, SystemUiOverlay.bottom],
    );
    SystemChrome.setSystemUIChangeCallback((systemOverlaysAreVisible) async {
      return;
    });
  }

  SchedulerBinding.instance.addPostFrameCallback((_) {
    FrameTimingOptimizer().optimizeImageRendering();
  });

  // Each Windows engine has its own decoded-image cache. Give additional
  // tab windows a smaller budget for offscreen images.
  final isSecondaryWindowsEngine = Platform.isWindows && isSecondaryWindow;
  final isSecondaryWindowsTabWindow =
      Platform.isWindows && tabWindowLaunch != null;
  final deferSecondaryServicesUntilShown =
      isSecondaryWindowsTabWindow && !startHidden && !startDraggingWindow;
  final imageCache = PaintingBinding.instance.imageCache;
  imageCache.maximumSize = isSecondaryWindowsEngine ? 100 : 200;
  final imageCacheMiB = isSecondaryWindowsTabWindow
      ? 24
      : (isSecondaryWindowsEngine ? 50 : 100);
  imageCache.maximumSizeBytes = imageCacheMiB * 1024 * 1024;

  // Initialize streaming service manager
  if (!kCbE2EFast) {
    if (isSecondaryWindow) {
      deferredSecondaryInitializers.add(() async {
        await StreamingServiceManager.initialize();
      });
    } else {
      await StreamingServiceManager.initialize();
    }
  }

  await setupServiceLocator();
  if (WindowsEngineHost.isAvailable) {
    EngineWindowLifetime.bind(
      operations: locator<OperationProgressController>(),
      torrents: locator<TorrentService>(),
      downloads: locator<LocalModelDownloads>(),
      windows: locator<DesktopWindowingService>(),
    );
  }
  debugPrint('Service locator initialized successfully');

  // Initialize preferences first for theme and language.
  if (isSecondaryWindow && !isPip) {
    deferredSecondaryInitializers.add(() async {
      try {
        final preferences = locator<UserPreferences>();
        await preferences.init();
        debugPrint('Deferred user preferences initialization completed');
      } catch (e) {
        debugPrint('Error initializing user preferences: $e');
      }
    });
    if (deferSecondaryServicesUntilShown) {
      await locator<LanguageController>().initialize();
    } else {
      deferredSecondaryInitializers.add(() async {
        await locator<LanguageController>().initialize();
      });
    }
  } else {
    try {
      final preferences = locator<UserPreferences>();
      await preferences.init();
      debugPrint('User preferences initialized successfully');
    } catch (e) {
      debugPrint('Error initializing user preferences: $e');
    }

    await locator<LanguageController>().initialize();
    if (kCbE2E) {
      try {
        await locator<UserPreferences>().setRememberTabWorkspaceEnabled(false);
      } catch (_) {}
    }
  }

  Future<void> initializeDataAndTags() async {
    try {
      final dbManager = locator<DatabaseManager>();
      if (!dbManager.isInitialized()) {
        await dbManager.initialize();
        debugPrint('Database manager initialized successfully');
      } else {
        debugPrint('Database manager already initialized');
      }
      // Folder view mode/sort/columns in memory, so the first tab and every
      // navigation open in the saved layout instead of flashing the default.
      await FolderDisplayPreferences.instance.warmUp();
      final networkCredService = locator<NetworkCredentialsService>();
      await networkCredService.init();

      await BatchTagManager.initialize();
      await TagManager.initialize();
      await TagColorManager.instance.initialize();
      // Load the tag hierarchy cache so the tag results view can show a tag's
      // child tags even before the tag management screens are opened.
      await TagHierarchyManager.instance.initialize();
      debugPrint('Data and tag services initialized successfully');
    } catch (e) {
      debugPrint('Error during data/tag initialization: $e');
    }
  }

  Future<void> initializeHeavyBackgroundServices() async {
    try {
      await locator<FolderThumbnailService>().initialize();
    } catch (e) {
      debugPrint('Error initializing folder thumbnail service: $e');
    }

    try {
      if (kDebugMode) {
        VideoThumbnailHelper.setVerboseLogging(true);
      }
      // Cache lookups and thumbnail generation load the disk index on demand.
      if (!isSecondaryWindowsTabWindow) {
        await VideoThumbnailHelper.initializeCache();
      }
    } catch (e) {
      debugPrint('Error initializing video thumbnail cache: $e');
    }

    try {
      await locator<AlbumService>().initialize();
    } catch (e) {
      debugPrint('Error initializing album service: $e');
    }
  }

  if (isSecondaryWindow && !isProgressWindow) {
    deferredSecondaryInitializers.add(initializeDataAndTags);
    if (!kCbE2EFast) {
      deferredSecondaryInitializers.add(initializeHeavyBackgroundServices);
    }
  } else {
    await initializeDataAndTags();
    debugPrint(
      'Startup: data and tags ready after ${startupStopwatch.elapsedMilliseconds}ms',
    );
  }
  // Nothing on the first frame depends on these: the thumbnail cache loads on
  // first use, and album monitoring probes every album folder, which stalls on
  // an offline share or a spun-down disk while the window is already visible.
  final deferHeavyServicesToFirstFrame =
      !kCbE2EFast && !(isSecondaryWindow && !isProgressWindow);

  if (env['CB_PIP_MODE'] == '1' &&
      (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
    Map<String, dynamic> args = {};
    final raw = env['CB_PIP_ARGS'];
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) args = decoded;
      } catch (_) {}
    }
    runApp(
      MaterialApp(
        theme: ThemeData.dark().copyWith(scaffoldBackgroundColor: Colors.black),
        debugShowCheckedModeBanner: false,
        builder: (context, child) =>
            LegacyMaterialBridge(child: child ?? const SizedBox.shrink()),
        home: DesktopPipWindow(args: args),
      ),
    );
    return;
  }

  // Dedicated video player window (desktop): boot straight into the player.
  if (startupVideoPath != null) {
    // This process booted on the deferred "secondary window" path, so the bits
    // the player actually needs must be initialized here. Preferences open
    // SQLite, which must not hold back the first frame: start it now and let
    // the player await the same in-flight initialization.
    unawaited(locator<UserPreferences>().init().catchError((_) {}));
    try {
      await locator<LanguageController>().initialize();
    } catch (_) {}

    // On Windows a spawned player was already created maximized in place.
    if (VideoWindowService.startupInitiallyMaximized() &&
        !VideoWindowService.startupPlacedByRunner()) {
      try {
        await windowManager.maximize();
      } catch (_) {}
    }

    runApp(VideoWindowApp(initialPath: startupVideoPath));
    return;
  }

  if (!isSecondaryWindow && !kCbE2E && !backgroundTorrentLaunch) {
    AppUpdateService.instance.scheduleStartupCheck(_announceAppUpdate);
  }
  if (!isSecondaryWindow && !kCbE2E && PcLinkHost.supported) {
    // Sharing with a USB headset, when the user left it on. Started from the
    // main window only: it owns the adb reverse for every connected device.
    Timer(const Duration(seconds: 3), PcLinkHost.instance.startIfEnabled);
  }
  if (!isSecondaryWindow && !kCbE2E && SubtitleBatchQueue.supported) {
    // The main window runs the AI subtitle queue and resumes it when it was
    // left running. A paused queue costs one small query per tick.
    final subtitleQueue = SubtitleBatchQueue.instance..runsJobs = true;
    Timer(const Duration(seconds: 15), subtitleQueue.ensureStarted);
  }

  final WindowStartupPayload? startupPayload =
      (torrentSources.isNotEmpty && !backgroundTorrentLaunch) ||
          folderLaunch.tabs.isNotEmpty
      ? WindowStartupPayload(
          tabs: [
            ...folderLaunch.tabs,
            for (final source
                in backgroundTorrentLaunch ? <String>[] : torrentSources)
              WindowTabPayload(
                path: TorrentLaunchRequest.pathFor(source),
                name: 'Torrent',
              ),
          ],
        )
      : kCbE2E && CbE2EConfig.startupPayload != null
      ? CbE2EConfig.startupPayload
      : WindowStartupPayload.fromEnvironment(
          encodedTabs: tabWindowLaunch?.encodedTabs,
        );
  if (tabWindowLaunch?.encodedTabs != null && startupPayload == null) {
    await WindowsEngineHost.closeOrExit(1);
    return;
  }
  final mainApp = ChangeNotifierProvider(
    create: (context) => locator<ThemeProvider>(),
    child: CBFileApp(
      startupPayload: startupPayload,
      windowAcrylicService: windowAcrylicService,
    ),
  );
  // ThemeProvider starts loading in its constructor. Await it before building
  // the host so a saved dark theme never flashes the default light frame.
  try {
    await locator<ThemeProvider>().ready;
  } catch (e) {
    debugPrint('Error loading saved appearance; using the default theme: $e');
  }
  final sharedWindows = sharedWindowCount > 0
      ? WindowsSharedEngineWindows()
      : null;
  if (sharedWindows == null) {
    runApp(mainApp);
  } else {
    locator<DesktopWindowingService>().openSharedWindow = sharedWindows.open;
    runWidget(
      sharedWindows.host(
        primary: mainApp,
        buildWindow: (payload) => ChangeNotifierProvider.value(
          value: locator<ThemeProvider>(),
          child: CBFileApp(
            startupPayload: payload,
            windowAcrylicService: windowAcrylicService,
          ),
        ),
      ),
    );
  }

  void openInitialSharedWindows() {
    if (sharedWindows == null) return;
    final payload = WindowStartupPayload(
      tabs: [WindowTabPayload(path: '#home', name: currentL10n.homeTab)],
    );
    for (var index = 1; index < sharedWindowCount; index++) {
      if (!sharedWindows.open(payload)) break;
    }
  }

  void startSecondaryServices() {
    for (final initializer in deferredSecondaryInitializers) {
      unawaited(initializer());
    }
  }

  if (startupVisibilityHeld) {
    unawaited(() async {
      await WidgetsBinding.instance.waitUntilFirstFrameRasterized;
      if (tabWindowLaunch != null && startupPayload != null) {
        // Startup tabs are inserted after the first frame. Paint that update
        // before revealing the window over the native drag preview.
        await SchedulerBinding.instance.endOfFrame;
      }
      try {
        final theme = locator<ThemeProvider>();
        if (theme.isWallpaperMode) {
          await WindowsNativeTabDragDropService.setWindowsSystemBackdrop(
            enabled: false,
          );
        } else {
          await windowAcrylicService.applyDesktopAcrylicBackground(
            isDesktopPlatform: true,
            isPipWindow: false,
            isDarkMode: theme.isDarkMode,
          );
        }
      } catch (e) {
        debugPrint('Error preparing the first app backdrop: $e');
      }
      try {
        await WindowsNativeTabDragDropService.setStartupVisibilityHeld(false);
        if (torrentSources.isNotEmpty) {
          await DesktopWindowingService.focusTorrentWindow();
        } else {
          await windowManager.show();
          await windowManager.focus();
          if (tabWindowLaunch != null) {
            await WindowsNativeTabDragDropService.forceActivateWindow();
          }
        }
        await tabWindowLaunch?.markReady();
        if (deferSecondaryServicesUntilShown) startSecondaryServices();
        openInitialSharedWindows();
      } catch (e) {
        debugPrint('Error revealing the first app frame: $e');
        if (tabWindowLaunch != null) await WindowsEngineHost.closeOrExit(1);
      }
    }());
  } else if (tabWindowLaunch != null) {
    unawaited(() async {
      await WidgetsBinding.instance.waitUntilFirstFrameRasterized;
      await tabWindowLaunch?.markReady();
      if (deferSecondaryServicesUntilShown) startSecondaryServices();
      openInitialSharedWindows();
    }());
  } else if (sharedWindows != null && sharedWindowCount > 1) {
    unawaited(
      WidgetsBinding.instance.waitUntilFirstFrameRasterized.then((_) {
        openInitialSharedWindows();
      }),
    );
  }

  debugPrint('Startup: runApp after ${startupStopwatch.elapsedMilliseconds}ms');
  // Preferences, tags and the first frame must not wait behind torrent index
  // upgrades or automatic imports on the same SQLite connection.
  // One download owner per app, never a player/spare window or E2E sandbox.
  if (!isSecondaryWindow && !isPip && !isDedicatedVideoWindow && !kCbE2E) {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      unawaited(
        locator<TorrentService>().initialize().catchError((Object error) {
          debugPrint('Torrent initialization failed: $error');
        }),
      );
    });
  }
  // Windows hosts the form in its own Flutter process. Let the torrent
  // screen warm it up, or start it on the first download request.
  if (!Platform.isWindows &&
      TorrentOptionsWindowService.isSupported &&
      !isSecondaryWindow &&
      !isPip &&
      !isDedicatedVideoWindow) {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      unawaited(TorrentOptionsWindowService.instance.warmUpIfNeeded());
    });
  }
  if (backgroundTorrentLaunch) {
    final receiver = TorrentBackgroundReceiver(locator<TorrentService>());
    unawaited(() async {
      for (final source in torrentSources) {
        await receiver.receiveSource(source);
      }
    }());
  }

  if (deferHeavyServicesToFirstFrame) {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      unawaited(initializeHeavyBackgroundServices());
    });
  }

  if (isSecondaryWindow &&
      startDraggingWindow &&
      !isProgressWindow &&
      !startHidden) {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      unawaited(
        WindowsNativeTabDragDropService.startTabWindowDrag(
          mergeTabs: startupPayload?.tabs ?? const <WindowTabPayload>[],
        ),
      );
    });
  }

  if (isSecondaryWindow &&
      !isProgressWindow &&
      !deferSecondaryServicesUntilShown &&
      deferredSecondaryInitializers.isNotEmpty) {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      startSecondaryServices();
    });
  }
}

/// Background update check result. A newer desktop release opens the toolbar
/// bell's Status Center once, with download/install actions inside the panel.
/// Mobile has no bell, so it gets a toast whose action opens the update dialog.
void _announceAppUpdate(AppUpdateInfo update, {int attempt = 0}) {
  if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
    AppUpdateService.instance.requestStartupNotification();
    return;
  }
  final context = navigatorKey.currentContext;
  final l10n = context != null && context.mounted
      ? AppLocalizations.of(context)
      : null;
  if (context == null || l10n == null) {
    // The UI may still be starting up; try again shortly.
    if (attempt < 10) {
      Timer(
        const Duration(seconds: 2),
        () => _announceAppUpdate(update, attempt: attempt + 1),
      );
    }
    return;
  }
  final ready =
      AppUpdateService.instance.phase == AppUpdatePhase.readyToInstall;
  AppToast.show(
    context,
    ready
        ? l10n.updateReadyTitle
        : update.version.isNotEmpty
        ? l10n.updateAvailableVersion(update.version)
        : l10n.updateAvailableGeneric,
    icon: PhosphorIconsLight.arrowCircleUp,
    duration: const Duration(seconds: 12),
    actionLabel: l10n.updateAction,
    onAction: () {
      final current = navigatorKey.currentContext;
      if (current != null && current.mounted) showAppUpdateDialog(current);
    },
  );
}

// Navigate directly to home screen - updated to use the tabbed interface
void goHome(BuildContext context) {
  try {
    if (!context.mounted) {
      debugPrint('Context not mounted, cannot navigate');
      return;
    }

    final route = MaterialPageRoute(builder: (_) => const TabMainScreen());

    Navigator.of(
      context,
      rootNavigator: true,
    ).pushAndRemoveUntil(route, (r) => false);
  } catch (e) {
    debugPrint('Error navigating home: $e');
    runApp(CBFileApp(windowAcrylicService: WindowAcrylicService()));
  }
}

class CBFileApp extends StatefulWidget {
  final WindowStartupPayload? startupPayload;
  final WindowAcrylicService windowAcrylicService;

  const CBFileApp({
    super.key,
    this.startupPayload,
    required this.windowAcrylicService,
  });

  @override
  State<CBFileApp> createState() => _CBFileAppState();
}

class _CBFileAppState extends State<CBFileApp>
    with WidgetsBindingObserver, WindowListener {
  final LanguageController _languageController = locator<LanguageController>();
  late final bool _isAdditionalWindow;
  late final GlobalKey<NavigatorState> _navigatorKey;
  int _acrylicSyncGeneration = 0;
  int _windowMutationAcrylicGeneration = 0;
  bool? _lastAppliedNativeBackdropDarkMode;
  AcrylicBackdropMode? _lastBackdropMode;
  double? _lastNativeGlassStrength;
  ValueNotifier<Locale>? _localeNotifier;

  @override
  void initState() {
    super.initState();
    _isAdditionalWindow =
        WindowsSharedEngineScope.of(context)?.isAdditional ?? false;
    _navigatorKey = _isAdditionalWindow
        ? GlobalKey<NavigatorState>()
        : navigatorKey;
    WidgetsBinding.instance.addObserver(this);
    if (!_isAdditionalWindow && (Platform.isWindows || Platform.isMacOS)) {
      windowManager.addListener(this);
    }

    SchedulerBinding.instance.addPostFrameCallback((_) {
      FrameTimingOptimizer().optimizeBeforeHeavyOperation();
    });

    if (Platform.isWindows && !_isAdditionalWindow) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _handleLaunchFiles();
      });
    }
    if (Platform.isAndroid) {
      // Meta Quest: detect Horizon OS and the immersive VR player.
      unawaited(QuestPlatform.init());
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _handleAndroidLaunchVideo();
      });
    }

    _localeNotifier = _languageController.languageNotifier;
    _localeNotifier?.addListener(_handleLocaleChanged);

    if (_useDesktopAcrylicVisuals) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final themeProvider = context.read<ThemeProvider>();
        _triggerAcrylicReapplyBurst(
          includeImmediate: true,
          forcedIsDarkMode: _resolveNativeBackdropDarkMode(themeProvider),
        );
      });
    }
  }

  void _handleLocaleChanged() => setState(() {});

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && Platform.isAndroid) {
      _handleAndroidLaunchVideo();
    }
  }

  @override
  void dispose() {
    if (!_isAdditionalWindow && (Platform.isWindows || Platform.isMacOS)) {
      windowManager.removeListener(this);
    }
    WidgetsBinding.instance.removeObserver(this);
    _localeNotifier?.removeListener(_handleLocaleChanged);
    super.dispose();
  }

  @override
  void onWindowMaximize() {
    if (!mounted) return;
    _scheduleAcrylicReapplyAfterWindowMutation();
  }

  @override
  void onWindowUnmaximize() {
    if (!mounted) return;
    _scheduleAcrylicReapplyAfterWindowMutation();
  }

  @override
  void onWindowRestore() {
    if (!mounted) return;
    _scheduleAcrylicReapplyAfterWindowMutation();
  }

  @override
  void onWindowMinimize() {
    if (!mounted) return;
    _scheduleAcrylicReapplyAfterWindowMutation();
  }

  @override
  void onWindowResize() {
    if (!mounted) return;
    _scheduleAcrylicReapplyAfterWindowMutation();
  }

  @override
  void onWindowResized() {
    if (!mounted) return;
    _scheduleAcrylicReapplyAfterWindowMutation();
  }

  @override
  void onWindowMove() {
    if (!mounted) return;
    _scheduleAcrylicReapplyAfterWindowMutation();
  }

  @override
  void onWindowMoved() {
    if (!mounted) return;
    _scheduleAcrylicReapplyAfterWindowMutation();
  }

  @override
  void onWindowEvent(String eventName) {
    if (!mounted) return;
    const acrylicSensitiveEvents = <String>{
      'maximize',
      'unmaximize',
      'minimize',
      'restore',
      'resize',
      'resized',
      'move',
      'moved',
      'focus',
      'blur',
    };
    if (acrylicSensitiveEvents.contains(eventName)) {
      _scheduleAcrylicReapplyAfterWindowMutation();
    }
  }

  void _scheduleAcrylicReapplyAfterWindowMutation() {
    // The Windows delegate restores the root material and child alpha together
    // after native sizing settles. Re-clearing the background from Dart here
    // races that restore and starts nested frame/style/reapply event bursts.
    if (Platform.isWindows) return;
    if (!(Platform.isWindows || Platform.isMacOS) ||
        !_useDesktopAcrylicVisuals) {
      return;
    }
    final themeProvider = context.read<ThemeProvider>();
    if (themeProvider.isWallpaperMode) {
      _disableNativeBackdrop();
      return;
    }

    final int generation = ++_windowMutationAcrylicGeneration;
    final bool isDarkMode = _resolveNativeBackdropDarkMode(themeProvider);
    const delaysMs = <int>[0, 40, 100, 180, 320, 560, 900, 1400];

    for (final delayMs in delaysMs) {
      unawaited(
        Future<void>.delayed(Duration(milliseconds: delayMs), () async {
          if (!mounted || generation != _windowMutationAcrylicGeneration) {
            return;
          }
          try {
            await windowManager.setBackgroundColor(Colors.transparent);
          } catch (_) {}
          _triggerAcrylicReapplyBurst(
            includeImmediate: true,
            forcedIsDarkMode: isDarkMode,
          );
        }),
      );
    }
  }

  bool get _useDesktopFluentShell =>
      (Platform.isWindows || Platform.isLinux || Platform.isMacOS) &&
      DesignSystemConfig.enableFluentDesktopShell &&
      !DesignSystemConfig.enableLegacyMaterialDesktopShell;

  bool get _useDesktopAcrylicVisuals =>
      !_isAdditionalWindow &&
      (Platform.isWindows || Platform.isLinux || Platform.isMacOS) &&
      DesignSystemConfig.enableDesktopAcrylicWindowBackground;

  ThemeData _resolveMaterialLightTheme(ThemeProvider provider) {
    final isDarkTheme = provider.currentTheme == AppThemeType.dark;
    return isDarkTheme
        ? ThemeConfig.getLightTheme(
            accentColor: provider.currentAccentColor,
            fontColor: provider.currentFontColor,
            uiFont: provider.currentUiFont,
          )
        : provider.themeData;
  }

  ThemeData _resolveMaterialDarkTheme(ThemeProvider provider) {
    final isDarkTheme = provider.currentTheme == AppThemeType.dark;
    return isDarkTheme
        ? provider.themeData
        : ThemeConfig.getDarkTheme(
            accentColor: provider.currentAccentColor,
            fontColor: provider.currentFontColor,
            uiFont: provider.currentUiFont,
          );
  }

  fluent.FluentThemeData _resolveFluentLightTheme(ThemeProvider provider) {
    final isDarkTheme = provider.currentTheme == AppThemeType.dark;
    return isDarkTheme
        ? FluentThemeConfig.getTheme(
            AppThemeType.light,
            accentColor: provider.currentAccentColor,
            fontColor: provider.currentFontColor,
            uiFont: provider.currentUiFont,
            acrylicStrength: provider.desktopBackdropStrength,
            glassBlurStrength: provider.desktopGlassBlurStrength,
            preferTransparentBackdrop:
                provider.backdropMode == AcrylicBackdropMode.dynamic,
          )
        : provider.fluentThemeData;
  }

  fluent.FluentThemeData _resolveFluentDarkTheme(ThemeProvider provider) {
    final isDarkTheme = provider.currentTheme == AppThemeType.dark;
    return isDarkTheme
        ? provider.fluentThemeData
        : FluentThemeConfig.getTheme(
            AppThemeType.dark,
            accentColor: provider.currentAccentColor,
            fontColor: provider.currentFontColor,
            uiFont: provider.currentUiFont,
            acrylicStrength: provider.desktopBackdropStrength,
            glassBlurStrength: provider.desktopGlassBlurStrength,
            preferTransparentBackdrop:
                provider.backdropMode == AcrylicBackdropMode.dynamic,
          );
  }

  bool _resolveNativeBackdropDarkMode(ThemeProvider provider) {
    if (provider.themeMode == ThemeMode.dark) {
      return true;
    }
    if (provider.themeMode == ThemeMode.light) {
      return provider.currentTheme == AppThemeType.dark;
    }
    return WidgetsBinding.instance.platformDispatcher.platformBrightness ==
        Brightness.dark;
  }

  void _triggerAcrylicReapplyBurst({
    bool includeImmediate = false,
    bool? forcedIsDarkMode,
  }) {
    if (!(Platform.isWindows || Platform.isMacOS) ||
        !_useDesktopAcrylicVisuals) {
      return;
    }
    final themeProvider = context.read<ThemeProvider>();
    if (themeProvider.isWallpaperMode) {
      _disableNativeBackdrop();
      return;
    }
    final bool isDarkMode =
        forcedIsDarkMode ?? _resolveNativeBackdropDarkMode(themeProvider);
    _lastAppliedNativeBackdropDarkMode = isDarkMode;

    final int generation = ++_acrylicSyncGeneration;
    // Windows owns recovery in its native window delegate. Repeating these
    // requests races show/resize and needlessly touches composition at startup.
    final List<int> delaysMs = Platform.isWindows
        ? <int>[0]
        : <int>[if (includeImmediate) 0, 80, 180, 320, 560];

    for (final int delayMs in delaysMs) {
      unawaited(
        Future<void>.delayed(Duration(milliseconds: delayMs), () async {
          if (!mounted || generation != _acrylicSyncGeneration) return;
          try {
            await widget.windowAcrylicService.applyDesktopAcrylicBackground(
              isDesktopPlatform: true,
              isPipWindow: false,
              isDarkMode: isDarkMode,
              strength: themeProvider.desktopBackdropStrength,
            );
          } catch (_) {}
        }),
      );
    }
  }

  void _disableNativeBackdrop() {
    // Cancel deferred reapplications before switching to the user's wallpaper.
    _acrylicSyncGeneration++;
    if (Platform.isMacOS) {
      unawaited(
        WindowAcrylicService.disableMacosBackground(
          isDarkMode: _resolveNativeBackdropDarkMode(
            context.read<ThemeProvider>(),
          ),
        ),
      );
      return;
    }
    if (!Platform.isWindows) return;
    unawaited(
      WindowsNativeTabDragDropService.setWindowsSystemBackdrop(enabled: false),
    );
  }

  Widget _buildMaterialHostApp(ThemeProvider themeProvider) {
    final lightTheme = _resolveMaterialLightTheme(themeProvider);
    final darkTheme = _resolveMaterialDarkTheme(themeProvider);
    final acrylicStrength = themeProvider.desktopBackdropStrength;
    final resolvedLightTheme = _useDesktopAcrylicVisuals
        ? createDesktopAcrylicMaterialBridgeTheme(
            baseTheme: lightTheme,
            brightness: Brightness.light,
            strength: acrylicStrength,
            glassBlurStrength: themeProvider.desktopGlassBlurStrength,
            preferTransparentBackdrop:
                themeProvider.backdropMode == AcrylicBackdropMode.dynamic,
          )
        : lightTheme;
    final resolvedDarkTheme = _useDesktopAcrylicVisuals
        ? createDesktopAcrylicMaterialBridgeTheme(
            baseTheme: darkTheme,
            brightness: Brightness.dark,
            strength: acrylicStrength,
            glassBlurStrength: themeProvider.desktopGlassBlurStrength,
            preferTransparentBackdrop:
                themeProvider.backdropMode == AcrylicBackdropMode.dynamic,
          )
        : darkTheme;

    return MaterialApp(
      title: 'CB File Hub',
      home: TabMainScreen(startupPayload: widget.startupPayload),
      navigatorKey: _navigatorKey,
      theme: resolvedLightTheme,
      darkTheme: resolvedDarkTheme,
      themeMode: themeProvider.themeMode,
      debugShowCheckedModeBanner: false,
      locale: _languageController.currentLocale,
      localizationsDelegates: const [
        AppLocalizationsDelegate(),
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('vi', ''),
        Locale('en', ''),
        Locale('tr', ''),
        Locale('zh', ''),
      ],
      builder: (context, child) {
        final wrappedChild = AppBusyCursorOverlay(
          child: FileBrowserOptionsScope(
            child: LegacyMaterialBridge(
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        );
        if (!_useDesktopAcrylicVisuals) return wrappedChild;
        return DesktopAcrylicBackdrop(
          brightness: Theme.of(context).brightness,
          child: wrappedChild,
        );
      },
    );
  }

  Widget _buildFluentHostApp(ThemeProvider themeProvider) {
    return fluent.FluentApp(
      title: 'CB File Hub',
      home: TabMainScreen(startupPayload: widget.startupPayload),
      navigatorKey: _navigatorKey,
      theme: _resolveFluentLightTheme(themeProvider),
      darkTheme: _resolveFluentDarkTheme(themeProvider),
      themeMode: switch (themeProvider.themeMode) {
        ThemeMode.system => fluent.ThemeMode.system,
        ThemeMode.light => fluent.ThemeMode.light,
        ThemeMode.dark => fluent.ThemeMode.dark,
      },
      debugShowCheckedModeBanner: false,
      locale: _languageController.currentLocale,
      localizationsDelegates: const [
        AppLocalizationsDelegate(),
        fluent.FluentLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('vi', ''),
        Locale('en', ''),
        Locale('tr', ''),
        Locale('zh', ''),
      ],
      builder: (context, child) {
        // FluentApp does not insert [ScaffoldMessenger]; MaterialApp does. Several
        // screens (e.g. [TabbedFolderListScreen]) and [NavigationController] use
        // [ScaffoldMessenger.of] for snackbars — wrap so those lookups succeed.
        final shell = ScaffoldMessenger(
          child: AppBusyCursorOverlay(
            child: FileBrowserOptionsScope(
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        );
        // Bridge sits under the Material Theme added below, so it is applied
        // to `shell` there rather than here.
        final brightness = fluent.FluentTheme.of(context).brightness;
        final resolvedTheme = brightness == Brightness.dark
            ? _resolveMaterialDarkTheme(themeProvider)
            : _resolveMaterialLightTheme(themeProvider);

        // Always wrap with Material Theme so ScrollbarThemeData is available
        // for Material Scrollbar widgets under the Fluent UI shell.
        final materialTheme = _useDesktopAcrylicVisuals
            ? createDesktopAcrylicMaterialBridgeTheme(
                baseTheme: resolvedTheme,
                brightness: brightness,
                strength: themeProvider.desktopBackdropStrength,
                glassBlurStrength: themeProvider.desktopGlassBlurStrength,
                preferTransparentBackdrop:
                    themeProvider.backdropMode == AcrylicBackdropMode.dynamic,
              )
            : resolvedTheme;

        Widget result = Theme(
          data: materialTheme,
          child: LegacyMaterialBridge(child: shell),
        );

        if (_useDesktopAcrylicVisuals) {
          result = DesktopAcrylicBackdrop(
            brightness: brightness,
            child: result,
          );
        }

        return result;
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();
    final bool isDarkMode = _resolveNativeBackdropDarkMode(themeProvider);
    final backdropMode = themeProvider.backdropMode;

    if (_useDesktopAcrylicVisuals && (Platform.isWindows || Platform.isMacOS)) {
      final modeChanged =
          _lastBackdropMode != null && _lastBackdropMode != backdropMode;
      final darkModeChanged = _lastAppliedNativeBackdropDarkMode != isDarkMode;

      final glassStrengthChanged =
          Platform.isMacOS &&
          _lastNativeGlassStrength != themeProvider.desktopGlassStrength;
      if (modeChanged || darkModeChanged || glassStrengthChanged) {
        _lastNativeGlassStrength = themeProvider.desktopGlassStrength;
        _lastAppliedNativeBackdropDarkMode = isDarkMode;
        _lastBackdropMode = backdropMode;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _triggerAcrylicReapplyBurst(
            includeImmediate: true,
            forcedIsDarkMode: isDarkMode,
          );
        });
      }
      _lastBackdropMode ??= backdropMode;
    }

    final shell = _useDesktopFluentShell
        ? _buildFluentHostApp(themeProvider)
        : _buildMaterialHostApp(themeProvider);
    final appContent = _isAdditionalWindow
        ? ColoredBox(
            color: themeProvider.themeData.scaffoldBackgroundColor.withValues(
              alpha: 1,
            ),
            child: shell,
          )
        : SafeNavigationWrapper(child: shell);
    final app = isDevOverlayEnabled
        ? DevOverlay(child: appContent)
        : appContent;

    return app;
  }
}
