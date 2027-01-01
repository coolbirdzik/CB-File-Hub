import 'package:cb_file_manager/design_system/primitives/cb_loading_text.dart';
import 'ssh/ssh_section.dart';
import 'ssh/ssh_workspace_screen.dart';
import 'torrent/torrent_screen.dart';
import '../../services/torrent/torrent_launch_request.dart';
import 'ssh/ssh_terminal_screen.dart';
import 'ssh/sftp_transfer_screen.dart';
import 'dart:io';
import '../../services/disk_cleaner/cleaner_paths.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:cb_file_manager/ui/screens/tag_management/tag_management_tab.dart';
import 'package:cb_file_manager/ui/tab_manager/core/tabbed_folder/tabbed_folder_list_screen.dart';
import 'package:cb_file_manager/ui/screens/network_browsing/network_connection_screen.dart';
import 'package:cb_file_manager/ui/screens/network_browsing/network_browser_screen.dart';
import 'package:cb_file_manager/ui/screens/network_browsing/smb_browser_screen.dart';
import 'network_browsing/mounted_smb_browser_screen.dart';
import 'package:cb_file_manager/ui/screens/network_browsing/ftp_browser_screen.dart';
import 'package:cb_file_manager/ui/screens/network_browsing/webdav_browser_screen.dart';
import 'package:cb_file_manager/ui/screens/media_gallery/image_viewer_screen.dart';
import 'package:cb_file_manager/ui/screens/video_library/video_library_files_screen.dart';
import 'package:cb_file_manager/ui/screens/video_library/video_library_settings_screen.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:cb_file_manager/ui/tab_manager/core/tab_manager.dart';
import 'package:cb_file_manager/bloc/network_browsing/network_browsing_bloc.dart';
import 'package:cb_file_manager/services/network_browsing/network_service_registry.dart';
import 'package:cb_file_manager/ui/screens/home/home_screen.dart';
import 'package:cb_file_manager/helpers/core/uri_utils.dart';
import 'package:cb_file_manager/helpers/files/archive_path_utils.dart';
import 'package:cb_file_manager/ui/screens/album_management/album_management_screen.dart';
import 'package:cb_file_manager/ui/screens/album_management/auto_rules_screen.dart';
import 'package:cb_file_manager/ui/screens/album_management/album_detail_screen.dart';
import 'package:cb_file_manager/services/album_service.dart';
import 'package:cb_file_manager/models/objectbox/album.dart';
import 'package:cb_file_manager/models/objectbox/video_library.dart';
import 'package:cb_file_manager/services/video_library_service.dart';
import 'package:cb_file_manager/ui/screens/gallery_hub/gallery_hub_screen.dart';
import 'package:cb_file_manager/ui/screens/video_library/video_hub_screen.dart';
import 'package:cb_file_manager/config/translation_helper.dart';
import 'package:cb_file_manager/config/languages/app_localizations.dart';
import '../utils/route.dart';
import 'trash_bin/trash_bin_screen.dart';
import 'subtitle_queue/subtitle_queue_screen.dart';
import 'settings/settings_screen.dart';
import 'backup_sync/backup_sync_screen.dart';
import 'ai_chat/ai_chat_screen.dart';
import 'cb_agent_cleaner/cb_agent_cleaner_screen.dart';
import 'package:path/path.dart' as pathlib;
import '../tab_manager/core/tab_paths.dart';
import '../tab_manager/core/tab_window_transfer.dart';
import 'media_gallery/device_media_sources.dart';

/// A router that handles system screens and special paths
class SystemScreenRouter {
  // Static map to cache actual widget instances by path+tabId
  static final Map<String, Widget> _cachedWidgets = {};

  // Track if we've already logged for a specific key
  static final Set<String> _loggedKeys = {};

  // Network service registry
  static final NetworkServiceRegistry _networkRegistry =
      NetworkServiceRegistry();

  /// Routes a special path to the appropriate screen
  /// Returns null if the path is not a system path
  static Widget? routeSystemPath(
    BuildContext context,
    String path,
    String tabId,
  ) {
    // Check if this is a system path by looking for the # prefix
    if (path.startsWith('#')) {
      // Handle different types of system paths
      return _handleSystemPaths(context, path, tabId);
    }

    // Check if this is a network path
    // Network paths start with protocol:// (smb://, ftp://, webdav://)
    if (_isNetworkPath(path)) {
      return _handleNetworkPath(context, path, tabId);
    }

    // Not a special path
    return null;
  }

  /// Handles system paths that start with #
  /// Handles system paths that start with #
  static Widget? _handleSystemPaths(
    BuildContext context,
    String path,
    String tabId,
  ) {
    // Create a cache key from the tab ID and path
    final String cacheKey = '$tabId:$path';
    if (path.startsWith('#torrents?')) {
      return TorrentScreen(
        tabId: tabId,
        initialSource: TorrentLaunchRequest.sourceFromPath(path),
      );
    }

    // 1. Handle static paths
    switch (path) {
      case '#home':
        return HomeScreen(tabId: tabId);
      case '#tags':
        return TagManagementTab(tabId: tabId);
      case '#gallery':
        return GalleryHubScreen(tabId: tabId);
      case '#video':
        return VideoHubScreen(tabId: tabId);
      case kSubtitleQueuePath:
        return SubtitleQueueScreen(tabId: tabId);
      case '#torrents':
        return TorrentScreen(tabId: tabId);
      case '#albums':
        return AlbumManagementScreen(tabId: tabId);
      case '#auto-rules':
        return const AutoRulesScreen();
      case '#trash':
        return TrashBinScreen(tabId: tabId);
      case '#settings':
        return const SettingsScreen();
      case '#backup-sync':
        return const BackupSyncScreen();
      case '#network':
        return NetworkConnectionScreen(tabId: tabId);
      case '#smb':
        if (Platform.isMacOS || Platform.isLinux) {
          return MountedSmbBrowserScreen(tabId: tabId);
        }
        return BlocProvider<NetworkBrowsingBloc>(
          create: (_) => NetworkBrowsingBloc(),
          child: SMBBrowserScreen(tabId: tabId),
        );
      case '#ssh':
        return SshWorkspaceScreen(tabId: tabId);
      case '#sftp':
        return SshWorkspaceScreen(tabId: tabId, sftpOnly: true);
      case '#ftp':
        return FTPBrowserScreen(tabId: tabId);
      case '#webdav':
        return WebDAVBrowserScreen(tabId: tabId);
      case '#cb-agent-cleaner':
        // Linux has only the leftover app data page.
        if (!CleanerPaths.isSupported && !Platform.isLinux) {
          return _buildErrorWidget(
            context,
            AppLocalizations.of(context)!.diskCleanerNotAvailable,
            cacheKey: cacheKey,
          );
        }
        return CbAgentCleanerScreen(tabId: tabId);
    }

    // 2. Handle dynamic paths
    final deviceMedia = DeviceMediaPath.tryParse(path);
    if (deviceMedia != null) {
      return DeviceMediaAlbumScreen(
        key: ValueKey('$tabId:$path'),
        tabId: tabId,
        location: deviceMedia,
      );
    }
    if (path == '#ssh/transfer' || path.startsWith('#ssh/transfer/')) {
      final profileId = path.length > '#ssh/transfer/'.length
          ? path.substring('#ssh/transfer/'.length)
          : null;
      return SftpTransferScreen(tabId: tabId, profileId: profileId);
    }
    if (SshSection.fromPath(path) case final section?) {
      return SshWorkspaceScreen(tabId: tabId, section: section);
    }
    if (path.startsWith('#ssh/session/')) {
      return SshTerminalScreen(
        tabId: tabId,
        profileId: path.substring('#ssh/session/'.length),
      );
    } else if (path.startsWith('#ai-chat')) {
      return _handleAiChatRoute(path, tabId);
    } else if (path.startsWith('#album/')) {
      return _handleAlbumRoute(path, tabId);
    } else if (path.startsWith('#video-library-settings/')) {
      return _handleVideoLibrarySettingsRoute(path, tabId);
    } else if (path.startsWith('#video-library/')) {
      return _handleVideoLibraryRoute(path, tabId);
    } else if (path.startsWith('#image?')) {
      return _handleImageRoute(context, path, tabId, cacheKey);
    } else if (path.startsWith('#search?tag=')) {
      return _handleSearchRoute(context, path, tabId, cacheKey);
    } else if (path.startsWith('#network/')) {
      _loggedKeys.add(cacheKey);
      return _handleNetworkPath(context, path, tabId);
    } else if (ArchivePathUtils.isArchiveBrowsePath(path)) {
      // Virtual archive browse paths are rendered by TabbedFolderListScreen.
      return null;
    }

    // Fallback for unknown system paths
    return _buildErrorWidget(
      context,
      '${context.tr.unknownSystemPath}: $path',
      cacheKey: cacheKey,
    );
  }

  static Widget _handleAlbumRoute(String path, String tabId) {
    final albumIdStr = path.substring('#album/'.length);
    final albumId = int.tryParse(albumIdStr);
    if (albumId != null) {
      return FutureBuilder<Album?>(
        future: AlbumService.instance.getAlbumById(albumId),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CbLoadingText());
          }
          if (snapshot.hasData && snapshot.data != null) {
            _syncTabName(context, tabId, snapshot.data!.name);
            return AlbumDetailScreen(album: snapshot.data!, tabId: tabId);
          }
          return Center(child: Text(context.tr.albumNotFound));
        },
      );
    }
    return Builder(
      builder: (context) => Center(child: Text(context.tr.invalidAlbumId)),
    );
  }

  /// Names the tab after the loaded album or library. Back/forward and tab
  /// restore only know the path, which would otherwise show the raw id.
  static void _syncTabName(BuildContext context, String tabId, String name) {
    final tabBloc = BlocProvider.of<TabManagerBloc>(context);
    final tab = tabBloc.state.tabs.where((t) => t.id == tabId).firstOrNull;
    if (tab != null && tab.name != name) {
      tabBloc.add(UpdateTabName(tabId, name));
    }
  }

  static Widget _handleImageRoute(
    BuildContext context,
    String path,
    String tabId,
    String cacheKey,
  ) {
    String filePath = '';
    final int qIndexImage = path.indexOf('?');
    if (qIndexImage != -1 && qIndexImage < path.length - 1) {
      final String query = path.substring(qIndexImage + 1);
      try {
        final params = Uri.splitQueryString(query);
        if (params.containsKey('path')) {
          filePath = UriUtils.safeDecodeComponent(params['path'] ?? '');
        }
      } catch (_) {
        // Ignore parsing errors; will show error widget below
      }
    }
    if (filePath.isEmpty) {
      return _buildErrorWidget(
        context,
        'Invalid image path',
        cacheKey: cacheKey,
      );
    }
    // Update tab name to image file name
    final tabBloc = BlocProvider.of<TabManagerBloc>(context);
    tabBloc.add(UpdateTabName(tabId, pathlib.basename(filePath)));
    return ImageViewerScreen(file: File(filePath));
  }

  static Widget _handleAiChatRoute(String path, String tabId) {
    String workspacePath = '';
    final queryIndex = path.indexOf('?');
    if (queryIndex != -1 && queryIndex < path.length - 1) {
      final query = path.substring(queryIndex + 1);
      try {
        final params = Uri.splitQueryString(query);
        if (params.containsKey('workspace')) {
          workspacePath = UriUtils.safeDecodeComponent(
            params['workspace'] ?? '',
          );
        }
      } catch (_) {
        workspacePath = '';
      }
    }
    return AiChatScreen(tabId: tabId, initialPath: workspacePath);
  }

  static Widget _handleVideoLibraryRoute(String path, String tabId) {
    final libraryIdStr = path.substring('#video-library/'.length);
    final libraryId = int.tryParse(libraryIdStr);
    if (libraryId != null) {
      return _VideoLibraryRoute(
        key: ValueKey('$tabId:$path'),
        libraryId: libraryId,
        tabId: tabId,
      );
    }
    return Builder(
      builder: (context) =>
          Center(child: Text(context.tr.invalidVideoLibraryId)),
    );
  }

  static Widget _handleVideoLibrarySettingsRoute(String path, String tabId) {
    final libraryIdStr = path.substring('#video-library-settings/'.length);
    final libraryId = int.tryParse(libraryIdStr);
    if (libraryId != null) {
      return FutureBuilder<VideoLibrary?>(
        future: VideoLibraryService().getLibraryById(libraryId),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CbLoadingText());
          }
          if (snapshot.hasData && snapshot.data != null) {
            _syncTabName(
              context,
              tabId,
              '${snapshot.data!.name} — ${context.tr.videoLibrarySettings}',
            );
            return VideoLibrarySettingsScreen(
              library: snapshot.data!,
              tabId: tabId,
            );
          }
          return Center(child: Text(context.tr.videoLibraryNotFound));
        },
      );
    }
    return Builder(
      builder: (context) =>
          Center(child: Text(context.tr.invalidVideoLibraryId)),
    );
  }

  static Widget _handleSearchRoute(
    BuildContext context,
    String path,
    String tabId,
    String cacheKey,
  ) {
    _cachedWidgets.remove(cacheKey);

    final String tag =
        UriUtils.extractTagFromSearchPath(path) ??
        path.substring('#search?tag='.length);

    final widget = TabbedFolderListScreen(
      key: ValueKey('tag_search_$cacheKey'),
      path: path,
      tabId: tabId,
      searchTag: tag,
      globalTagSearch: true,
      showAppBar: !(Platform.isAndroid || Platform.isIOS),
    );

    _loggedKeys.add(cacheKey);
    return widget;
  }

  /// Handles network paths (smb://, ftp://, etc.)
  static Widget _handleNetworkPath(
    BuildContext context,
    String path,
    String tabId,
  ) {
    // Create a cache key from the tab ID and path
    final String cacheKey = '$tabId:$path';
    try {
      // Check if we already have a cached widget for this network path
      if (_cachedWidgets.containsKey(cacheKey)) {
        // Only log once to avoid spamming
        if (!_loggedKeys.contains(cacheKey)) {
          _loggedKeys.add(cacheKey);
        }
        return _cachedWidgets[cacheKey]!;
      }

      // Extract display name for tab title
      final String displayName = _getNetworkDisplayName(path);

      // Update tab name to show the current connection
      final tabBloc = BlocProvider.of<TabManagerBloc>(context);
      tabBloc.add(UpdateTabName(tabId, displayName));

      Widget networkBrowserWidget = NetworkBrowserScreen(
        key: ValueKey(cacheKey), // Use cache key as widget key for stability
        path: path,
        tabId: tabId,
        showAppBar: true, // Explicitly set to true
      );

      // Cache the network browser widget
      _cachedWidgets[cacheKey] = networkBrowserWidget;

      return networkBrowserWidget;
    } catch (e) {
      _loggedKeys.add(cacheKey);
      // Fallback for navigation errors
      return _buildErrorWidget(
        context,
        '${context.tr.cannotOpenNetworkPath}: $path',
        cacheKey: cacheKey,
      );
    }
  }

  /// Get a nice display name for network paths
  static String _getNetworkDisplayName(String path) {
    // Extract a display name from the path
    final parts = path.split('://');
    if (parts.length < 2) {
      return path;
    }

    final protocol = parts[0].toUpperCase();
    final address = parts[1].split('/').first;

    return '$address ($protocol)';
  }

  /// Builds an error widget for unknown paths
  static Widget _buildErrorWidget(
    BuildContext context,
    String message, {
    String? cacheKey,
  }) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            PhosphorIconsLight.warningCircle,
            size: 64,
            color: Theme.of(context).colorScheme.error,
          ),
          const SizedBox(height: 16),
          Text(
            message,
            style: const TextStyle(fontSize: 18),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: () {
              // Kiểm tra xem Navigator có thể pop() không
              if (Navigator.of(context).canPop()) {
                RouteUtils.safePopDialog(context);
              } else {
                // Nếu không thể pop, hãy thử chuyển về tab mặc định
                try {
                  final tabBloc = BlocProvider.of<TabManagerBloc>(context);
                  // Kiểm tra xem có tab nào không
                  if (tabBloc.state.tabs.isNotEmpty) {
                    // Chuyển đến tab đầu tiên
                    tabBloc.add(SwitchToTab(tabBloc.state.tabs.first.id));
                  }
                } catch (e) {
                  if (cacheKey != null) {
                    _loggedKeys.add(cacheKey);
                  }
                }
              }
            },
            child: Text(context.tr.goBack),
          ),
        ],
      ),
    );
  }

  /// Checks if a path is a network path
  static bool _isNetworkPath(String path) {
    // Basic check for network protocols
    return path.startsWith('smb://') ||
        (path.startsWith('ftp://') ||
            path.startsWith('ftps://') ||
            path.startsWith('sftp://')) ||
        path.startsWith('webdav://') ||
        // Also check if this path matches an active connection in the registry
        _networkRegistry.isNetworkPath(path);
  }

  /// Clears the widget cache and logs when a specific tab should be rebuilt
  /// Call this when you need to force refresh a tab
  static void clearWidgetCache([String? specificTabId]) {
    if (specificTabId != null) {
      // Remove only entries for this tab
      _cachedWidgets.removeWhere((key, _) => key.startsWith('$specificTabId:'));
      _loggedKeys.removeWhere((key) => key.startsWith('$specificTabId:'));
    } else {
      _cachedWidgets.clear();
      _loggedKeys.clear();
    }
  }

  /// Refreshes a specific system path or all system paths
  /// Useful when the app needs to refresh tag-related screens
  static void refreshSystemPath(String? path, String? tabId) {
    if (path != null && tabId != null) {
      // Create the cache key
      final String cacheKey = '$tabId:$path';

      // Remove this specific path from cache
      _cachedWidgets.remove(cacheKey);
      _loggedKeys.remove(cacheKey);
    } else if (tabId != null) {
      // Clear all paths for this tab
      clearWidgetCache(tabId);
    } else {
      // Clear all caches
      clearWidgetCache();
    }
  }
}

class _VideoLibraryRoute extends StatefulWidget {
  const _VideoLibraryRoute({
    super.key,
    required this.libraryId,
    required this.tabId,
  });

  final int libraryId;
  final String tabId;

  @override
  State<_VideoLibraryRoute> createState() => _VideoLibraryRouteState();
}

class _VideoLibraryRouteState extends State<_VideoLibraryRoute> {
  // The destination consumes the transfer on mount. Keep its metadata and the
  // database future stable when the tab rebuilds around the file screen.
  late final VideoLibrary? _transferredLibrary = _readTransferredLibrary();
  late final Future<VideoLibrary?> _library = VideoLibraryService()
      .getLibraryById(widget.libraryId);

  VideoLibrary? _readTransferredLibrary() {
    final metadata = TabWindowTransfer.peekInitial(widget.tabId)['library'];
    if (metadata is! Map || metadata['id'] != widget.libraryId) return null;
    return VideoLibrary.fromDatabaseMap(Map<String, Object?>.from(metadata));
  }

  @override
  Widget build(BuildContext context) {
    final transferred = _transferredLibrary;
    if (transferred != null) {
      return VideoLibraryFilesScreen(library: transferred, tabId: widget.tabId);
    }
    return FutureBuilder<VideoLibrary?>(
      future: _library,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CbLoadingText());
        }
        final library = snapshot.data;
        if (library == null) {
          return Center(child: Text(context.tr.videoLibraryNotFound));
        }
        SystemScreenRouter._syncTabName(context, widget.tabId, library.name);
        return VideoLibraryFilesScreen(library: library, tabId: widget.tabId);
      },
    );
  }
}
