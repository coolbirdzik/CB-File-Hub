import 'dart:io';
import 'desktop_backdrop_strength_control.dart';
import '../../components/video/mobile_subtitle_sheet.dart';
import '../../../services/media/mobile_subtitle_worker.dart';
import 'default_file_manager_settings.dart';
import 'file_browser_settings_section.dart';
import 'pc_link_settings_section.dart';
import 'package:cb_file_manager/services/pc_link/pc_link_host.dart';
import 'package:cb_file_manager/ui/components/common/file_browser_preference_option.dart';

import 'package:cb_native/cb_native.dart';
import 'package:material_ui/material_ui.dart';
import 'folder_view_mode_preference_control.dart';
import 'package:cb_file_manager/design_system/cb_design_system.dart';
import 'package:cb_file_manager/helpers/core/user_preferences.dart';
import 'package:cb_file_manager/config/language_controller.dart';
import 'package:cb_file_manager/ui/tab_manager/core/tab_manager.dart';
import 'package:cb_file_manager/ui/tab_manager/core/tab_paths.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:cb_file_manager/helpers/media/video_thumbnail_helper.dart';
import 'package:cb_file_manager/helpers/network/network_thumbnail_helper.dart';
import 'package:cb_file_manager/helpers/core/app_path_helper.dart';
import 'package:cb_file_manager/ui/screens/settings/cache_management_screen.dart';
import 'package:cb_file_manager/ui/screens/settings/database_settings_screen.dart';
import 'package:cb_file_manager/ui/screens/backup_sync/backup_sync_screen.dart';
import 'package:cb_file_manager/ui/screens/folder_list/folder_list_state.dart';
import 'package:cb_file_manager/ui/utils/format_utils.dart';
import 'package:cb_file_manager/ui/utils/platform_utils.dart';
import 'package:cb_file_manager/ui/utils/route.dart';
import 'package:cb_file_manager/ui/utils/view_mode_utils.dart';
import 'package:cb_file_manager/config/theme_config.dart';
import 'package:cb_file_manager/config/design_system_config.dart';
import 'package:cb_file_manager/providers/theme_provider.dart';
import 'package:cb_file_manager/models/database/database_manager.dart';
import 'package:cb_file_manager/models/local_ai/local_ai_advisor_model.dart';
import 'package:cb_file_manager/services/video_library_cache_service.dart';
import 'package:file_picker/file_picker.dart';
import 'package:cb_file_manager/config/languages/app_localizations.dart';
import 'package:cb_file_manager/config/translation_helper.dart';
import 'package:cb_file_manager/ui/components/common/app_toast.dart';
import 'package:cb_file_manager/ui/screens/settings/ai_settings_section.dart';
import 'package:cb_file_manager/ui/screens/settings/local_ai_advisor_settings_section.dart';
import 'package:cb_file_manager/ui/screens/settings/settings_navigation.dart';
import 'package:cb_file_manager/ui/screens/settings/context_menu_layout_settings_screen.dart';
import 'package:cb_file_manager/ui/screens/permissions/permission_explainer_screen.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:cb_file_manager/core/service_locator.dart';
import 'package:cb_file_manager/services/tab_activity/tab_activity_manager.dart';
import 'package:cb_file_manager/services/app_update/app_update_models.dart';
import 'package:cb_file_manager/services/app_update/app_update_service.dart';
import 'package:cb_file_manager/ui/components/app_update/app_update_dialog.dart';
import 'package:cb_file_manager/ui/components/keyboard_shortcuts/keyboard_shortcuts_view.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final UserPreferences _preferences = UserPreferences.instance;
  final LanguageController _languageController = LanguageController();
  final DatabaseManager _databaseManager = DatabaseManager.getInstance();
  String _currentLanguageCode = 'en';
  bool _isLoading = true;

  // Video thumbnail percentage value
  int _videoThumbnailPercentage = 30;

  // Thumbnail generation mode ('fast' or 'custom')
  String _thumbnailMode = 'fast';

  // Max concurrent thumbnail generation tasks
  int _maxConcurrency = 4;

  // Show file tags setting
  bool _showFileTags = true;
  bool _showRecentFoldersOnHome = true;
  bool _savingHomePrivacy = false;
  // Fallback view mode for folders without their own saved view mode.
  ViewMode _defaultViewMode = ViewMode.list;
  FolderViewModePreference _folderViewModePreference =
      FolderViewModePreference.mediaGrid;
  FileThumbnailFitMode _fileThumbnailFitMode = FileThumbnailFitMode.cover;
  TagThumbnailFitMode _tagThumbnailFitMode = TagThumbnailFitMode.contain;
  bool _rememberTabWorkspace = false;
  // Tab inactive threshold (in minutes). 0 means auto-suspend disabled.
  int _tabInactiveThresholdMinutes =
      UserPreferences.defaultTabInactiveThresholdMinutes;

  // Use system default app for video (false = in-app player by default)
  bool _useSystemDefaultForVideo = false;
  bool _openVideoInNewWindow = true;
  VideoWheelAction _videoWheelAction = VideoWheelAction.volume;
  int _videoKeyboardSeekSeconds =
      UserPreferences.defaultVideoKeyboardSeekSeconds;
  bool _videoSeekAcceleration = false;
  bool _isThemeExpanded = false;
  String _appVersion = '';
  bool _updatesSupported = false;

  static const String _appAuthor = 'COOLBIRDZIK - ngtanhung41@gmail.com';
  static const String _appWebsite = 'coolbird.net';

  static const double _sectionGap = 8;

  static const String _aiProvidersSectionId = 'aiProviders';
  static const String _localAiSectionId = 'localAi';
  static const String _aiSubtitlesSectionId = 'aiSubtitles';

  /// Which sections are open, by id. Every section starts collapsed so the
  /// page reads as a short menu; kept for the app session so reopening
  /// Settings shows the groups the user was working in.
  static final Map<String, bool> _expandedSections = <String, bool>{};

  // Database section state
  int _totalTagCount = 0;
  int _totalFileCount = 0;
  bool _isDatabaseStatsLoading = false;

  // Cache info (sizes are on-disk bytes)
  bool _isLoadingCacheInfo = false;
  String? _cacheRootPath;
  int? _networkThumbnailBytes;
  int? _networkThumbnailFiles;
  int? _videoThumbnailBytes;
  int? _videoThumbnailFiles;
  int? _videoLibraryBytes;
  int? _videoLibraryFiles;
  int? _tempFilesBytes;
  int? _tempFilesCount;
  int? _tagThumbnailBytes;
  int? _tagThumbnailFiles;

  // Targets for [pendingSettingsAnchor].
  final GlobalKey _aiProvidersKey = GlobalKey();
  final GlobalKey _localAiKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    pendingSettingsAnchor.addListener(_scrollToPendingAnchor);
    _loadPreferences();
    _loadCacheInfo();
    _loadAppInfo();
    _loadDatabaseStats();
    _loadUpdateSupport();
  }

  @override
  void dispose() {
    pendingSettingsAnchor.removeListener(_scrollToPendingAnchor);
    super.dispose();
  }

  /// Scrolls to the section another screen asked for. Sections exist only
  /// after preferences load, so this also runs when loading finishes.
  void _scrollToPendingAnchor() {
    final pending = pendingSettingsAnchor.value;
    if (pending == null || _isLoading) return;
    // The section may be collapsed; open it so the scroll lands on content.
    final sectionId = switch (pending) {
      SettingsAnchor.aiProviders => _aiProvidersSectionId,
      SettingsAnchor.localAi => _localAiSectionId,
    };
    final opening = _expandedSections[sectionId] != true;
    if (opening) {
      setState(() => _expandedSections[sectionId] = true);
      // While the section animates open the page is still short, and
      // ensureVisible clamps to the current extent: scroll once it is open.
      Future<void>.delayed(
        CbDurations.normal + const Duration(milliseconds: 40),
        _scrollToAnchorTarget,
      );
    } else {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _scrollToAnchorTarget(),
      );
    }
  }

  void _scrollToAnchorTarget() {
    final anchor = pendingSettingsAnchor.value;
    if (!mounted || anchor == null) return;
    final target = switch (anchor) {
      SettingsAnchor.aiProviders => _aiProvidersKey,
      SettingsAnchor.localAi => _localAiKey,
    }.currentContext;
    if (target == null) return;
    pendingSettingsAnchor.value = null;
    Scrollable.ensureVisible(
      target,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _loadUpdateSupport() async {
    final distribution = await AppUpdateService.instance.resolveDistribution();
    if (!mounted) return;
    setState(() {
      _updatesSupported = distribution != AppDistribution.unsupported;
    });
  }

  Future<void> _loadAppInfo() async {
    try {
      final info = await PackageInfo.fromPlatform();
      final version = info.version.trim();
      final build = info.buildNumber.trim();
      final fullVersion = build.isEmpty ? version : '$version.$build';
      if (!mounted) return;
      setState(() {
        _appVersion = fullVersion;
      });
    } catch (e) {
      debugPrint('Error loading app info: $e');
    }
  }

  Future<void> _loadPreferences() async {
    try {
      await _preferences.init();
      final percentage = await _preferences.getVideoThumbnailPercentage();
      final thumbnailMode = await _preferences.getThumbnailMode();
      final maxConcurrency = await _preferences.getMaxThumbnailConcurrency();
      final showFileTags = await _preferences.getShowFileTags();
      final showRecentFoldersOnHome = await _preferences
          .getShowRecentFoldersOnHome();
      final defaultViewMode = _supportedDefaultViewMode(
        await _preferences.getViewMode(),
      );
      final folderViewModePreference = await _preferences
          .getFolderViewModePreference();
      final fileThumbnailFitMode = await _preferences.getFileThumbnailFitMode();
      final tagThumbnailFitMode = await _preferences.getTagThumbnailFitMode();
      final rememberTabWorkspace = await _preferences
          .getRememberTabWorkspaceEnabled();
      final useSystemDefaultForVideo = await _preferences
          .getUseSystemDefaultForVideo();
      final openVideoInNewWindow = await _preferences.getOpenVideoInNewWindow();
      final videoWheelAction = await _preferences.getVideoWheelAction();
      final videoKeyboardSeekSeconds = await _preferences
          .getVideoKeyboardSeekSeconds();
      final videoSeekAcceleration = await _preferences
          .getVideoSeekAcceleration();
      final tabInactiveMinutes = await _preferences
          .getTabInactiveThresholdMinutes();
      _preferences.isUsingDatabaseStorage();

      if (mounted) {
        setState(() {
          _currentLanguageCode = _languageController.currentLocale.languageCode;
          _videoThumbnailPercentage = percentage;
          _thumbnailMode = thumbnailMode;
          _maxConcurrency = maxConcurrency;
          _showFileTags = showFileTags;
          _showRecentFoldersOnHome = showRecentFoldersOnHome;
          _defaultViewMode = defaultViewMode;
          _folderViewModePreference = folderViewModePreference;
          _fileThumbnailFitMode = fileThumbnailFitMode;
          _tagThumbnailFitMode = tagThumbnailFitMode;
          _rememberTabWorkspace = rememberTabWorkspace;
          _useSystemDefaultForVideo = useSystemDefaultForVideo;
          _openVideoInNewWindow = openVideoInNewWindow;
          _videoWheelAction = videoWheelAction;
          _videoKeyboardSeekSeconds = videoKeyboardSeekSeconds;
          _videoSeekAcceleration = videoSeekAcceleration;
          _tabInactiveThresholdMinutes = tabInactiveMinutes;
          _isLoading = false;
        });
        _scrollToPendingAnchor();
      }
    } catch (e) {
      debugPrint('Error loading preferences: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
        _scrollToPendingAnchor();
        final l10n = AppLocalizations.of(context)!;
        AppToast.error(context, '${l10n.errorLoadingTags}$e');
      }
    }
  }

  Future<void> _updateLanguage(String languageCode) async {
    await _languageController.changeLanguage(languageCode);
    setState(() {
      _currentLanguageCode = languageCode;
    });

    if (mounted) {
      final l10n = AppLocalizations.of(context)!;
      AppToast.success(context, '${l10n.language} ${l10n.save}');
    }
  }

  Future<void> _updateVideoThumbnailPercentage(int percentage) async {
    await _preferences.setVideoThumbnailPercentage(percentage);
    setState(() {
      _videoThumbnailPercentage = percentage;
    });

    await VideoThumbnailHelper.refreshThumbnailPercentage();

    if (mounted) {
      final l10n = AppLocalizations.of(context)!;
      AppToast.success(context, '${l10n.thumbnailPositionUpdated}$percentage%');
    }
  }

  Future<void> _updateThumbnailMode(String mode) async {
    await _preferences.setThumbnailMode(mode);
    setState(() {
      _thumbnailMode = mode;
    });

    await VideoThumbnailHelper.refreshThumbnailMode();

    if (mounted) {
      final l10n = AppLocalizations.of(context)!;
      AppToast.success(
        context,
        mode == 'fast' ? l10n.thumbnailModeFast : l10n.thumbnailModeCustom,
      );
    }
  }

  Future<void> _updateMaxConcurrency(int concurrency) async {
    await _preferences.setMaxThumbnailConcurrency(concurrency);
    setState(() {
      _maxConcurrency = concurrency;
    });

    await VideoThumbnailHelper.refreshMaxConcurrency();
  }

  Future<void> _updateShowFileTags(bool showTags) async {
    await _preferences.setShowFileTags(showTags);
    setState(() {
      _showFileTags = showTags;
    });

    if (mounted) {
      final l10n = AppLocalizations.of(context)!;
      AppToast.success(
        context,
        showTags ? l10n.fileTagsEnabled : l10n.fileTagsDisabled,
      );
    }
  }

  /// Maps legacy `gridPreview` to grid and, off desktop, `columns` to list so
  /// the select always shows an option it actually offers.
  ViewMode _supportedDefaultViewMode(ViewMode mode) {
    final normalized = ViewModeUtils.normalize(mode);
    if (!isDesktopPlatform && normalized == ViewMode.columns) {
      return ViewMode.list;
    }
    return normalized;
  }

  Future<void> _updateDefaultViewMode(ViewMode mode) async {
    final saved = await _preferences.setViewMode(mode);
    if (saved && mounted) {
      setState(() {
        _defaultViewMode = mode;
      });
    }
  }

  Future<void> _updateFolderViewModePreference(
    FolderViewModePreference mode,
  ) async {
    final saved = await _preferences.setFolderViewModePreference(mode);
    if (saved && mounted) {
      setState(() => _folderViewModePreference = mode);
    }
  }

  Future<void> _updateTagThumbnailFitMode(TagThumbnailFitMode mode) async {
    final saved = await _preferences.setTagThumbnailFitMode(mode);
    if (saved && mounted) {
      setState(() {
        _tagThumbnailFitMode = mode;
      });
    }
  }

  Future<void> _updateFileThumbnailFitMode(FileThumbnailFitMode mode) async {
    final saved = await _preferences.setFileThumbnailFitMode(mode);
    if (saved && mounted) {
      setState(() {
        _fileThumbnailFitMode = mode;
      });
    }
  }

  Future<void> _updateShowRecentFoldersOnHome(bool enabled) async {
    setState(() => _savingHomePrivacy = true);
    try {
      final saved = await _preferences.setShowRecentFoldersOnHome(enabled);
      if (!mounted) return;
      if (saved) {
        setState(() => _showRecentFoldersOnHome = enabled);
      } else {
        AppToast.error(context, context.tr.homePrivacySaveFailed);
      }
    } catch (_) {
      if (mounted) AppToast.error(context, context.tr.homePrivacySaveFailed);
    } finally {
      if (mounted) setState(() => _savingHomePrivacy = false);
    }
  }

  Future<void> _updateRememberTabWorkspace(bool enabled) async {
    await _preferences.setRememberTabWorkspaceEnabled(enabled);
    if (!enabled) {
      await _preferences.clearLastOpenedTabPath();
      await _preferences.clearDrawerSectionStates();
    }

    setState(() {
      _rememberTabWorkspace = enabled;
    });
  }

  Future<void> _updateTabInactiveThresholdMinutes(int minutes) async {
    final clamped = minutes.clamp(
      UserPreferences.minTabInactiveThresholdMinutes,
      UserPreferences.maxTabInactiveThresholdMinutes,
    );
    await _preferences.setTabInactiveThresholdMinutes(clamped);
    if (locator.isRegistered<TabActivityManager>()) {
      locator<TabActivityManager>().setInactiveThreshold(
        Duration(minutes: clamped),
      );
    }
    if (mounted) {
      setState(() {
        _tabInactiveThresholdMinutes = clamped;
      });
    }
  }

  Future<void> _updateVideoWheelAction(VideoWheelAction value) async {
    await _preferences.setVideoWheelAction(value);
    if (mounted) setState(() => _videoWheelAction = value);
  }

  Future<void> _updateVideoKeyboardSeekSeconds(int value) async {
    await _preferences.setVideoKeyboardSeekSeconds(value);
    if (mounted) setState(() => _videoKeyboardSeekSeconds = value);
  }

  Future<void> _updateVideoSeekAcceleration(bool value) async {
    await _preferences.setVideoSeekAcceleration(value);
    if (mounted) setState(() => _videoSeekAcceleration = value);
  }

  Future<void> _updateOpenVideoInNewWindow(bool value) async {
    await _preferences.setOpenVideoInNewWindow(value);
    setState(() => _openVideoInNewWindow = value);
    if (mounted) {
      final l10n = AppLocalizations.of(context)!;
      AppToast.success(
        context,
        value
            ? l10n.openVideoInNewWindowEnabled
            : l10n.openVideoInNewWindowDisabled,
      );
    }
  }

  Future<void> _updateUseSystemDefaultForVideo(bool value) async {
    await _preferences.setUseSystemDefaultForVideo(value);
    setState(() => _useSystemDefaultForVideo = value);
    if (mounted) {
      final l10n = AppLocalizations.of(context)!;
      AppToast.success(
        context,
        value
            ? l10n.useSystemDefaultForVideoEnabled
            : l10n.useSystemDefaultForVideoDisabled,
      );
    }
  }

  Future<void> _loadCacheInfo() async {
    try {
      if (mounted) {
        setState(() {
          _isLoadingCacheInfo = true;
        });
      }

      final root = await AppPathHelper.getRootDir();
      final networkStats = await NetworkThumbnailHelper().getCacheStats();
      final videoDir = await AppPathHelper.getVideoCacheDir();
      final tempDir = await AppPathHelper.getTempFilesDir();
      final tagThumbDir = await AppPathHelper.getTagThumbnailDir();

      final videoStats = await _directoryStats(videoDir);
      final tempStats = await _directoryStats(tempDir);
      final tagThumbStats = await _directoryStats(tagThumbDir);

      // Video library cache stats
      final videoLibDir = await VideoLibraryCacheService.instance
          .getCacheDirectory();
      final videoLibStats = await _directoryStats(videoLibDir);

      if (!mounted) return;
      setState(() {
        _cacheRootPath = root.path;

        _networkThumbnailBytes = (networkStats['totalSize'] as int?) ?? 0;
        _networkThumbnailFiles = (networkStats['fileCount'] as int?) ?? 0;

        _videoThumbnailBytes = videoStats.totalBytes;
        _videoThumbnailFiles = videoStats.fileCount;

        _videoLibraryBytes = videoLibStats.totalBytes;
        _videoLibraryFiles = videoLibStats.fileCount;

        _tempFilesBytes = tempStats.totalBytes;
        _tempFilesCount = tempStats.fileCount;

        _tagThumbnailBytes = tagThumbStats.totalBytes;
        _tagThumbnailFiles = tagThumbStats.fileCount;
      });
    } catch (e) {
      debugPrint('Error loading cache info: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingCacheInfo = false;
        });
      }
    }
  }

  static Future<_DirectoryStats> _directoryStats(Directory dir) async {
    try {
      if (!await dir.exists()) {
        return const _DirectoryStats(fileCount: 0, totalBytes: 0);
      }

      final native = await NativeFs.directorySize(directories: [dir.path]);
      if (native != null) {
        return _DirectoryStats(
          fileCount: native.files,
          totalBytes: native.bytes,
        );
      }

      int totalBytes = 0;
      int fileCount = 0;
      await for (final entity in dir.list(
        recursive: true,
        followLinks: false,
      )) {
        if (entity is File) {
          try {
            totalBytes += await entity.length();
            fileCount++;
          } catch (_) {}
        }
      }
      return _DirectoryStats(fileCount: fileCount, totalBytes: totalBytes);
    } catch (_) {
      return const _DirectoryStats(fileCount: 0, totalBytes: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          // Header bar giống như file browser
          Container(
            height: 56,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(PhosphorIconsLight.arrowLeft),
                  onPressed: () => _handleBack(context),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    AppLocalizations.of(context)!.settings,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CbLoadingText())
                : SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildInterfaceSection(),
                        const SizedBox(height: _sectionGap),
                        _buildFileBrowserSection(),
                        const SizedBox(height: _sectionGap),
                        if (Platform.isWindows ||
                            Platform.isLinux ||
                            Platform.isMacOS) ...[
                          _buildSectionCard(
                            id: 'defaultFileManager',
                            title: context.tr.defaultFileManager,
                            icon: PhosphorIconsLight.star,
                            summary: context.tr.defaultFileManagerSet,
                            // Its own 12px inset plus this lines its text up with
                            // the other rows (16 + 20 + 16 from the card edge).
                            children: const [
                              Padding(
                                padding: EdgeInsets.only(left: 40, right: 4),
                                child: DefaultFileManagerSettings(),
                              ),
                            ],
                          ),
                          const SizedBox(height: _sectionGap),
                        ],
                        if (PcLinkHost.supported) ...[
                          _buildSectionCard(
                            id: 'pcLink',
                            title: context.tr.pcLinkSettingsTitle,
                            icon: PhosphorIconsLight.plugsConnected,
                            summary: context.tr.pcLinkEnable,
                            children: const [
                              Padding(
                                padding: EdgeInsets.only(left: 40, right: 4),
                                child: PcLinkSettingsSection(),
                              ),
                            ],
                          ),
                          const SizedBox(height: _sectionGap),
                        ],
                        _buildMediaSettingsSection(),
                        const SizedBox(height: _sectionGap),
                        // AI subtitles are a video feature with their own
                        // models, kept apart from CB Agent's chat models.
                        if (MobileSubtitleWorker.supported) ...[
                          _buildSectionCard(
                            id: _aiSubtitlesSectionId,
                            title: context.tr.aiSubtitles,
                            icon: PhosphorIconsLight.subtitles,
                            summary: [
                              context.tr.aiModelSpeech,
                              context.tr.language,
                              context.tr.aiSubtitleFilesSection,
                            ].join(', '),
                            children: const [MobileSubtitleSettings()],
                          ),
                          const SizedBox(height: _sectionGap),
                        ],
                        if (isDesktopPlatform) ...[
                          LocalAiAdvisorSettingsSection(
                            buildSectionCard:
                                ({
                                  required String title,
                                  required IconData icon,
                                  required List<Widget> children,
                                }) => _buildSectionCard(
                                  id: _aiSubtitlesSectionId,
                                  title: title,
                                  icon: icon,
                                  summary: [
                                    context.tr.aiModelSpeech,
                                    context.tr.aiModelTranslation,
                                    context.tr.aiSubtitleFilesSection,
                                  ].join(', '),
                                  children: children,
                                ),
                            buildCompactSettingTile: _buildCompactSettingTile,
                            purposes: const {
                              LocalModelPurpose.speech,
                              LocalModelPurpose.translation,
                            },
                          ),
                          const SizedBox(height: _sectionGap),
                        ],
                        _buildSystemSection(),
                        const SizedBox(height: _sectionGap),
                        _buildAppDataSection(),
                        const SizedBox(height: _sectionGap),
                        AiSettingsSection(
                          key: _aiProvidersKey,
                          buildSectionCard:
                              ({
                                required String title,
                                required IconData icon,
                                required List<Widget> children,
                              }) => _buildSectionCard(
                                id: _aiProvidersSectionId,
                                title: title,
                                icon: icon,
                                summary: context.tr.aiSearchAgentDescription,
                                children: children,
                              ),
                          buildCompactSettingTile: _buildCompactSettingTile,
                        ),
                        const SizedBox(height: _sectionGap),
                        LocalAiAdvisorSettingsSection(
                          key: _localAiKey,
                          buildSectionCard:
                              ({
                                required String title,
                                required IconData icon,
                                required List<Widget> children,
                              }) => _buildSectionCard(
                                id: _localAiSectionId,
                                title: title,
                                icon: PhosphorIconsLight.cpu,
                                summary: context.tr.localAiAgentSummary,
                                children: children,
                              ),
                          buildCompactSettingTile: _buildCompactSettingTile,
                          // Subtitle models have a card of their own.
                          purposes: const {LocalModelPurpose.chat},
                        ),
                        const SizedBox(height: _sectionGap),
                        _buildAboutSection(),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  /// Return to the previous tab location, or close a standalone settings tab.
  void _handleBack(BuildContext context) {
    // Try to get TabManagerBloc
    TabManagerBloc? tabBloc;
    try {
      tabBloc = context.read<TabManagerBloc>();
    } catch (_) {
      tabBloc = null;
    }

    if (tabBloc != null) {
      final activeTab = tabBloc.state.activeTab;
      if (activeTab != null) {
        if (tabBloc.backNavigationToPath(activeTab.id) == null) {
          tabBloc.add(CloseTab(activeTab.id));
        }
        return;
      }
    }

    // Fallback to navigator pop
    Navigator.of(context).pop();
  }

  Widget _buildInterfaceSection() {
    final l10n = AppLocalizations.of(context)!;
    return _buildSectionCard(
      id: 'interface',
      title: l10n.interface,
      icon: PhosphorIconsLight.paintBrush,
      summary: [
        l10n.language,
        l10n.showFileTags,
        l10n.defaultViewMode,
      ].join(', '),
      children: [
        _buildLanguageCollapseTile(),
        _buildThemeCollapseTile(),
        _buildCompactSettingTile(
          title: AppLocalizations.of(context)!.showFileTags,
          subtitle: AppLocalizations.of(context)!.showFileTagsToggleDescription,
          icon: PhosphorIconsLight.tag,
          trailing: Switch(
            value: _showFileTags,
            onChanged: _updateShowFileTags,
          ),
        ),
        _buildCompactSettingTile(
          title: context.tr.showRecentFoldersOnHome,
          subtitle: context.tr.showRecentFoldersOnHomeDescription,
          icon: PhosphorIconsLight.clockCounterClockwise,
          trailing: Switch(
            value: _showRecentFoldersOnHome,
            onChanged: _savingHomePrivacy
                ? null
                : _updateShowRecentFoldersOnHome,
          ),
        ),
        _buildDefaultViewModeTile(),
        FolderViewModePreferenceControl(
          value: _folderViewModePreference,
          onChanged: _updateFolderViewModePreference,
        ),
        _buildCompactSettingTile(
          title: AppLocalizations.of(context)!.fileThumbnailFit,
          subtitle: AppLocalizations.of(context)!.fileThumbnailFitDescription,
          icon: PhosphorIconsLight.imageSquare,
          trailing: CbSelect<FileThumbnailFitMode>(
            value: _fileThumbnailFitMode,
            onChanged: _updateFileThumbnailFitMode,
            items: [
              CbSelectItem(
                value: FileThumbnailFitMode.cover,
                label: AppLocalizations.of(context)!.thumbnailFitCover,
              ),
              CbSelectItem(
                value: FileThumbnailFitMode.contain,
                label: AppLocalizations.of(context)!.thumbnailFitContain,
              ),
            ],
          ),
        ),
        _buildCompactSettingTile(
          title: AppLocalizations.of(context)!.tagThumbnailFit,
          subtitle: AppLocalizations.of(context)!.tagThumbnailFitDescription,
          icon: PhosphorIconsLight.image,
          trailing: CbSelect<TagThumbnailFitMode>(
            value: _tagThumbnailFitMode,
            onChanged: _updateTagThumbnailFitMode,
            items: [
              CbSelectItem(
                value: TagThumbnailFitMode.contain,
                label: AppLocalizations.of(context)!.thumbnailFitContain,
              ),
              CbSelectItem(
                value: TagThumbnailFitMode.cover,
                label: AppLocalizations.of(context)!.thumbnailFitCover,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFileBrowserSection() {
    final l10n = AppLocalizations.of(context)!;
    return _buildSectionCard(
      id: 'fileBrowser',
      title: l10n.fileBrowserSettings,
      icon: PhosphorIconsLight.folderOpen,
      summary: FileBrowserPreferenceOption.available()
          .take(3)
          .map((option) => option.label(l10n))
          .join(', '),
      children: const [FileBrowserSettingsSection()],
    );
  }

  Widget _buildSystemSection() {
    final l10n = AppLocalizations.of(context)!;
    return _buildSectionCard(
      id: 'system',
      title: l10n.system,
      icon: PhosphorIconsLight.gear,
      summary: [
        l10n.rememberTabWorkspace,
        l10n.contextMenuLayout,
        if (isDesktopPlatform) l10n.shortcutsTitle,
      ].join(', '),
      children: [
        _buildCompactSettingTile(
          title: AppLocalizations.of(context)!.rememberTabWorkspace,
          subtitle: AppLocalizations.of(
            context,
          )!.rememberTabWorkspaceDescription,
          icon: PhosphorIconsLight.clockCounterClockwise,
          trailing: Switch(
            value: _rememberTabWorkspace,
            onChanged: _updateRememberTabWorkspace,
          ),
        ),
        _buildCompactSettingTile(
          title: AppLocalizations.of(context)!.contextMenuLayout,
          subtitle: AppLocalizations.of(context)!.contextMenuLayoutDescription,
          icon: PhosphorIconsLight.listDashes,
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const ContextMenuLayoutSettingsScreen(),
              ),
            );
          },
        ),
        if (isDesktopPlatform)
          _buildCompactSettingTile(
            title: AppLocalizations.of(context)!.shortcutsTitle,
            subtitle: AppLocalizations.of(context)!.shortcutsSubtitle,
            icon: PhosphorIconsLight.keyboard,
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const KeyboardShortcutsScreen(),
                ),
              );
            },
          ),
        if (Platform.isAndroid || Platform.isIOS || Platform.isMacOS)
          _buildCompactSettingTile(
            title: l10n.permissionsTitle,
            subtitle: l10n.permissionsSubtitle,
            icon: PhosphorIconsLight.shieldCheck,
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  fullscreenDialog: true,
                  builder: (_) => const PermissionExplainerScreen(),
                ),
              );
            },
          ),
        _buildTabInactiveThresholdTile(),
      ],
    );
  }

  Widget _buildAboutSection() {
    return _buildSectionCard(
      id: 'about',
      title: AppLocalizations.of(context)!.about,
      icon: PhosphorIconsLight.info,
      summary: _appVersion.isEmpty
          ? _appWebsite
          : 'v$_appVersion • $_appWebsite',
      children: [
        if (_updatesSupported) _buildAppUpdateTile(),
        _buildCompactSettingTile(
          title: AppLocalizations.of(context)!.aboutApp,
          subtitle:
              '${AppLocalizations.of(context)!.appDescription} • v${_appVersion.isEmpty ? '-' : _appVersion} • $_appAuthor',
          icon: PhosphorIconsLight.info,
          trailing: TextButton.icon(
            onPressed: _openWebsite,
            icon: const Icon(PhosphorIconsLight.globe, size: 16),
            label: const Text(_appWebsite),
          ),
          onTap: _openWebsite,
        ),
      ],
    );
  }

  Widget _buildAppUpdateTile() {
    final service = AppUpdateService.instance;
    return ListenableBuilder(
      listenable: service,
      builder: (context, _) {
        final l10n = AppLocalizations.of(context)!;
        final update = service.update;
        final String subtitle;
        switch (service.phase) {
          case AppUpdatePhase.checking:
            subtitle = l10n.updateChecking;
          case AppUpdatePhase.upToDate:
            subtitle = l10n.updateUpToDate;
          case AppUpdatePhase.available:
            subtitle = update != null && update.version.isNotEmpty
                ? l10n.updateAvailableVersion(update.version)
                : l10n.updateAvailableGeneric;
          case AppUpdatePhase.downloading:
            final progress = service.progress;
            subtitle = progress == null
                ? l10n.updateDownloading
                : '${l10n.updateDownloading} ${(progress * 100).floor()}%';
          case AppUpdatePhase.readyToInstall:
            subtitle = l10n.updateReadyTitle;
          case AppUpdatePhase.installing:
            subtitle = l10n.updateInstalling;
          case AppUpdatePhase.error:
            subtitle = service.error ?? l10n.updateFailed;
          case AppUpdatePhase.idle:
            subtitle = _appVersion.isEmpty
                ? l10n.checkForUpdates
                : l10n.updateCurrentVersion(_appVersion);
        }
        return _buildCompactSettingTile(
          title: l10n.checkForUpdates,
          subtitle: subtitle,
          icon: PhosphorIconsLight.arrowCircleUp,
          trailing: CbButton(
            label: service.hasUpdate ? l10n.updateAction : l10n.checkForUpdates,
            variant: service.hasUpdate
                ? CbButtonVariant.primary
                : CbButtonVariant.secondary,
            size: CbButtonSize.sm,
            loading: service.phase == AppUpdatePhase.checking,
            onPressed: () => showAppUpdateDialog(context),
          ),
          onTap: () => showAppUpdateDialog(context),
        );
      },
    );
  }

  Widget _buildDefaultViewModeTile() {
    final l10n = AppLocalizations.of(context)!;
    return _buildCompactSettingTile(
      title: l10n.defaultViewMode,
      subtitle: l10n.defaultViewModeDescription,
      icon: PhosphorIconsLight.eye,
      trailing: CbSelect<ViewMode>(
        value: _defaultViewMode,
        onChanged: _updateDefaultViewMode,
        items: [
          CbSelectItem(
            value: ViewMode.list,
            label: l10n.viewModeList,
            icon: PhosphorIconsLight.list,
          ),
          CbSelectItem(
            value: ViewMode.tiles,
            label: l10n.viewModeTiles,
            icon: PhosphorIconsLight.gridNine,
          ),
          CbSelectItem(
            value: ViewMode.grid,
            label: l10n.viewModeGrid,
            icon: PhosphorIconsLight.squaresFour,
          ),
          CbSelectItem(
            value: ViewMode.details,
            label: l10n.viewModeDetails,
            icon: PhosphorIconsLight.listBullets,
          ),
          if (isDesktopPlatform)
            CbSelectItem(
              value: ViewMode.columns,
              label: l10n.viewModeColumns,
              icon: PhosphorIconsLight.columns,
            ),
          CbSelectItem(
            value: ViewMode.tree,
            label: l10n.viewModeTree,
            icon: PhosphorIconsLight.treeView,
          ),
        ],
      ),
    );
  }

  Widget _buildMediaSettingsSection() {
    final l10n = AppLocalizations.of(context)!;
    return _buildSectionCard(
      id: 'video',
      title: l10n.video,
      icon: PhosphorIconsLight.videoCamera,
      summary: [
        if (isDesktopPlatform) l10n.videoWheelAction,
        l10n.thumbnailMode,
        l10n.maxConcurrency,
      ].join(', '),
      children: [
        _buildCompactSettingTile(
          title: AppLocalizations.of(context)!.useSystemDefaultForVideo,
          subtitle: AppLocalizations.of(
            context,
          )!.useSystemDefaultForVideoDescription,
          icon: PhosphorIconsLight.arrowSquareOut,
          trailing: Switch(
            value: _useSystemDefaultForVideo,
            onChanged: _updateUseSystemDefaultForVideo,
          ),
        ),
        if (Platform.isWindows || Platform.isLinux || Platform.isMacOS)
          _buildCompactSettingTile(
            title: AppLocalizations.of(context)!.openVideoInNewWindow,
            subtitle: AppLocalizations.of(
              context,
            )!.openVideoInNewWindowDescription,
            icon: PhosphorIconsLight.appWindow,
            trailing: Switch(
              value: _openVideoInNewWindow,
              onChanged: _updateOpenVideoInNewWindow,
            ),
          ),
        if (Platform.isWindows || Platform.isLinux || Platform.isMacOS)
          _buildCompactSettingTile(
            title: AppLocalizations.of(context)!.videoWheelAction,
            subtitle: AppLocalizations.of(context)!.videoWheelActionDescription,
            icon: PhosphorIconsLight.mouseScroll,
            trailing: CbSelect<VideoWheelAction>(
              value: _videoWheelAction,
              onChanged: _updateVideoWheelAction,
              items: [
                CbSelectItem(
                  value: VideoWheelAction.volume,
                  label: AppLocalizations.of(context)!.videoWheelVolume,
                ),
                CbSelectItem(
                  value: VideoWheelAction.seek,
                  label: AppLocalizations.of(context)!.videoWheelSeek,
                ),
              ],
            ),
          ),
        if (isDesktopPlatform)
          _buildCompactSettingTile(
            title: context.tr.videoKeyboardSeekStep,
            subtitle: context.tr.videoKeyboardSeekStepDescription,
            icon: PhosphorIconsLight.keyboard,
            trailing: CbSelect<int>(
              value: _videoKeyboardSeekSeconds,
              onChanged: _updateVideoKeyboardSeekSeconds,
              items: [
                for (
                  var seconds = 1;
                  seconds <= UserPreferences.maxVideoKeyboardSeekSeconds;
                  seconds++
                )
                  CbSelectItem(
                    value: seconds,
                    label: context.tr.videoSeekSeconds(seconds),
                  ),
              ],
            ),
          ),
        _buildCompactSettingTile(
          title: context.tr.videoSeekAcceleration,
          subtitle: context.tr.videoSeekAccelerationDescription,
          icon: PhosphorIconsLight.fastForward,
          trailing: Switch(
            value: _videoSeekAcceleration,
            onChanged: _updateVideoSeekAcceleration,
          ),
        ),
        ValueListenableBuilder<bool>(
          valueListenable: _preferences.videoThumbnailViewportOnly,
          builder: (context, enabled, _) => _buildCompactSettingTile(
            title: context.tr.videoThumbnailViewportOnly,
            subtitle: context.tr.videoThumbnailViewportOnlyDescription,
            icon: PhosphorIconsLight.eye,
            trailing: Switch(
              value: enabled,
              onChanged: (value) async {
                await _preferences.setVideoThumbnailViewportOnly(value);
              },
            ),
          ),
        ),
        _buildCompactSettingTile(
          title: l10n.thumbnailMode,
          subtitle: _thumbnailMode == 'custom'
              ? l10n.thumbnailModeCustomDescription
              : l10n.thumbnailModeFastDescription,
          icon: PhosphorIconsLight.lightning,
          trailing: CbSelect<String>(
            value: _thumbnailMode,
            onChanged: _updateThumbnailMode,
            items: [
              CbSelectItem(value: 'fast', label: l10n.thumbnailModeFast),
              CbSelectItem(value: 'custom', label: l10n.thumbnailModeCustom),
            ],
          ),
        ),
        // The extraction position only applies to custom mode.
        if (_thumbnailMode == 'custom')
          _buildSliderSetting(
            title: l10n.thumbnailPosition,
            subtitle: l10n.thumbnailDescription,
            icon: PhosphorIconsLight.timer,
            valueLabel: '$_videoThumbnailPercentage%',
            slider: CbSlider(
              value: _videoThumbnailPercentage.toDouble(),
              min: UserPreferences.minVideoThumbnailPercentage.toDouble(),
              max: UserPreferences.maxVideoThumbnailPercentage.toDouble(),
              divisions: 20,
              onChanged: (value) {
                setState(() {
                  _videoThumbnailPercentage = value.round();
                });
              },
              onChangeEnd: (value) {
                _updateVideoThumbnailPercentage(value.round());
              },
            ),
          ),
        _buildSliderSetting(
          title: l10n.maxConcurrency,
          subtitle: l10n.maxConcurrencyDescription,
          icon: PhosphorIconsLight.cpu,
          valueLabel: '$_maxConcurrency',
          slider: CbSlider(
            value: _maxConcurrency.toDouble(),
            min: UserPreferences.minThumbnailConcurrency.toDouble(),
            max: UserPreferences.maxThumbnailConcurrency.toDouble(),
            divisions: 31,
            onChanged: (value) {
              setState(() {
                _maxConcurrency = value.round();
              });
            },
            onChangeEnd: (value) {
              _updateMaxConcurrency(value.round());
            },
          ),
        ),
      ],
    );
  }

  /// A setting row (icon, title, one-line hint, current value) with its
  /// slider underneath, aligned to the text of the surrounding tiles.
  Widget _buildSliderSetting({
    required String title,
    required String subtitle,
    required IconData icon,
    required String valueLabel,
    required Widget slider,
  }) {
    final theme = Theme.of(context);
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 2),
        Text(
          subtitle,
          style: TextStyle(
            fontSize: 12,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
    final value = SizedBox(
      width: 44,
      child: Text(
        valueLabel,
        textAlign: TextAlign.end,
        style: TextStyle(
          fontWeight: FontWeight.w600,
          color: context.cbColors.icon,
          fontSize: 13,
        ),
      ),
    );
    final control = Semantics(container: true, child: slider);

    return LayoutBuilder(
      builder: (context, constraints) {
        // Wide: the slider sits where the other rows keep their control,
        // instead of stretching across the whole window.
        final inline = constraints.maxWidth >= 640;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
          child: inline
              ? Row(
                  children: [
                    Icon(icon, size: 20),
                    const SizedBox(width: 16),
                    Expanded(child: text),
                    const SizedBox(width: 16),
                    SizedBox(width: 240, child: control),
                    value,
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(icon, size: 20),
                        const SizedBox(width: 16),
                        Expanded(child: text),
                        value,
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(left: 28),
                      child: control,
                    ),
                  ],
                ),
        );
      },
    );
  }

  /// Cache, tag database and backup, one row each; the details live on the
  /// screens these rows open.
  Widget _buildAppDataSection() {
    final l10n = AppLocalizations.of(context)!;
    final totalBytes =
        (_networkThumbnailBytes ?? 0) +
        (_videoThumbnailBytes ?? 0) +
        (_videoLibraryBytes ?? 0) +
        (_tempFilesBytes ?? 0) +
        (_tagThumbnailBytes ?? 0);
    final totalFiles =
        (_networkThumbnailFiles ?? 0) +
        (_videoThumbnailFiles ?? 0) +
        (_videoLibraryFiles ?? 0) +
        (_tempFilesCount ?? 0) +
        (_tagThumbnailFiles ?? 0);
    final cacheSummary = _cacheRootPath == null
        ? l10n.cacheManagementDescription
        : '${FormatUtils.formatFileSize(totalBytes)} • '
              '${l10n.cacheFilesLabel}: $totalFiles';
    final databaseSummary = _isDatabaseStatsLoading
        ? l10n.databaseDescription
        : '${l10n.totalUniqueTags}: $_totalTagCount • '
              '${l10n.taggedFiles}: $_totalFileCount';

    return _buildSectionCard(
      id: 'appData',
      title: l10n.appDataManagement,
      icon: PhosphorIconsLight.hardDrives,
      summary: [
        l10n.cacheManagement,
        l10n.databaseSettings,
        l10n.backupAndSync,
      ].join(', '),
      children: [
        _buildCompactSettingTile(
          title: l10n.cacheManagement,
          subtitle: cacheSummary,
          icon: PhosphorIconsLight.broom,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: l10n.refreshCacheInfo,
                visualDensity: VisualDensity.compact,
                icon: const Icon(PhosphorIconsLight.arrowsClockwise, size: 16),
                onPressed: _isLoadingCacheInfo ? null : _refreshCacheInfo,
              ),
              const SizedBox(width: 4),
              CbButton(
                label: l10n.manage,
                variant: CbButtonVariant.secondary,
                size: CbButtonSize.sm,
                onPressed: _openCacheManager,
              ),
            ],
          ),
          onTap: _openCacheManager,
        ),
        _buildCompactSettingTile(
          title: l10n.databaseSettings,
          subtitle: databaseSummary,
          icon: PhosphorIconsLight.database,
          onTap: _openAdvancedDatabaseSettings,
        ),
        _buildCompactSettingTile(
          title: l10n.backupAndSync,
          subtitle: l10n.backupRestoreDescription,
          icon: PhosphorIconsLight.archive,
          onTap: _openBackupAndSync,
        ),
      ],
    );
  }

  Future<void> _refreshCacheInfo() async {
    await _loadCacheInfo();
    if (!mounted) return;
    AppToast.success(context, AppLocalizations.of(context)!.cacheInfoUpdated);
  }

  Future<void> _openCacheManager() async {
    await RouteUtils.showAcrylicDialog<void>(
      context: context,
      builder: (dialogContext) {
        final mediaQuery = MediaQuery.of(dialogContext);
        final maxDialogWidth = mediaQuery.size.width * 0.88;
        final maxDialogHeight = mediaQuery.size.height * 0.82;

        return Dialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 28,
            vertical: 24,
          ),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: maxDialogWidth.clamp(560.0, 980.0),
              maxHeight: maxDialogHeight.clamp(420.0, 900.0),
            ),
            child: const CacheManagementScreen(embedded: true),
          ),
        );
      },
    );
    if (mounted) {
      await _loadCacheInfo();
    }
  }

  Future<void> _loadDatabaseStats() async {
    if (!mounted) return;

    setState(() {
      _isDatabaseStatsLoading = true;
    });

    try {
      await _databaseManager.initialize();

      // Get all unique tags
      final allTags = await _databaseManager.getAllUniqueTags();
      if (!mounted) return;

      _totalTagCount = allTags.length;

      // Count unique files with at least one tag using a single efficient SQL query
      // (replaces the previous O(n) loop that called findFilesByTag per tag)
      _totalFileCount = await _databaseManager.countUniqueTaggedFiles();
    } catch (e) {
      debugPrint('Error loading database stats: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isDatabaseStatsLoading = false;
        });
      }
    }
  }

  /// Opens Backup & Sync inside the current tab (same pattern as #settings)
  /// so it does not cover the tab bar; falls back to a route when no tab host.
  void _openBackupAndSync() {
    TabManagerBloc? tabBloc;
    try {
      tabBloc = context.read<TabManagerBloc>();
    } catch (_) {
      tabBloc = null;
    }

    final activeTab = tabBloc?.state.activeTab;
    if (tabBloc != null && activeTab != null) {
      tabBloc.add(UpdateTabPath(activeTab.id, kBackupSyncPath));
      tabBloc.add(
        UpdateTabName(
          activeTab.id,
          AppLocalizations.of(context)!.backupAndSync,
        ),
      );
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const BackupSyncScreen()),
    );
  }

  Future<void> _openAdvancedDatabaseSettings() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const DatabaseSettingsScreen()),
    );
    // Tags may have been imported or cleared there.
    if (mounted) await _loadDatabaseStats();
  }

  /// A settings group that folds down to its header row. [summary] names a
  /// few of the settings inside so the collapsed page still says where
  /// things live. [id] keys the open/closed state; it defaults to [title].
  Widget _buildSectionCard({
    String? id,
    required String title,
    required IconData icon,
    required List<Widget> children,
    String? summary,
  }) {
    final key = id ?? title;
    final expanded = _expandedSections[key] ?? false;
    final colors = context.cbColors;
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: CbRadii.lgAll,
        side: BorderSide(color: colors.strokeSubtle),
      ),
      child: CbExpander(
        flush: true,
        expanded: expanded,
        onExpansionChanged: (value) =>
            setState(() => _expandedSections[key] = value),
        headerPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        contentPadding: const EdgeInsets.only(bottom: 6),
        leading: Icon(icon, size: 20),
        title: Text(
          title,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          overflow: TextOverflow.ellipsis,
        ),
        // Once open, the rows themselves say what is inside.
        subtitle: summary == null || expanded ? null : Text(summary),
        children: [
          Divider(height: 1, thickness: 1, color: colors.strokeSubtle),
          const SizedBox(height: 4),
          ...children,
        ],
      ),
    );
  }

  Future<void> _openWebsite() async {
    await launchUrl(
      Uri.https(_appWebsite),
      mode: LaunchMode.externalApplication,
    );
  }

  Widget _buildCompactSettingTile({
    required String title,
    required String subtitle,
    required IconData icon,
    Widget? trailing,
    VoidCallback? onTap,
    int subtitleMaxLines = 1,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      minLeadingWidth: 20,
      horizontalTitleGap: 16,
      visualDensity: const VisualDensity(vertical: -1),
      leading: Icon(icon, size: 20),
      title: Text(
        title,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(
          fontSize: 12,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        maxLines: subtitleMaxLines,
        overflow: TextOverflow.ellipsis,
      ),
      trailing:
          trailing ??
          (onTap != null
              ? const Icon(PhosphorIconsLight.caretRight, size: 16)
              : null),
      onTap: onTap,
    );
  }

  /// Preset values offered to the user for the tab inactive threshold.
  /// 0 means "off" (no auto-suspend).
  static const List<int> _tabInactivePresetMinutes = <int>[
    0,
    1,
    15,
    30,
    60,
    120,
    240,
    480,
    24 * 60,
  ];

  String _formatTabInactiveThresholdLabel(int minutes) {
    final l10n = AppLocalizations.of(context)!;
    if (minutes <= 0) {
      return l10n.tabInactiveThresholdDisabled;
    }
    if (minutes < 60) {
      return '$minutes ${l10n.tabInactiveThresholdMinutesValue}';
    }
    final hours = minutes ~/ 60;
    final remaining = minutes % 60;
    if (remaining == 0) {
      return '$hours ${l10n.tabInactiveThresholdHoursValue}';
    }
    return '$hours ${l10n.tabInactiveThresholdHoursValue} '
        '$remaining ${l10n.tabInactiveThresholdMinutesValue}';
  }

  Widget _buildTabInactiveThresholdTile() {
    final l10n = AppLocalizations.of(context)!;
    final current = _tabInactiveThresholdMinutes;

    // Presets, plus the current value if it is not one of them, so a
    // user-entered value is never lost.
    final values = <int>{..._tabInactivePresetMinutes, current}.toList()
      ..sort();

    return _buildCompactSettingTile(
      title: l10n.tabInactiveThreshold,
      subtitle: l10n.tabInactiveThresholdDescription,
      subtitleMaxLines: 2,
      icon: PhosphorIconsLight.moon,
      trailing: CbSelect.fromValues<int>(
        values: values,
        value: current,
        labelBuilder: _formatTabInactiveThresholdLabel,
        onChanged: _updateTabInactiveThresholdMinutes,
      ),
    );
  }

  Widget _buildThemeCollapseTile() {
    return Consumer<ThemeProvider>(
      builder: (context, themeProvider, _) {
        final currentTheme = themeProvider.currentTheme;
        final currentThemeName =
            ThemeConfig.themeNames[currentTheme] ?? currentTheme.name;
        final currentAccent = themeProvider.currentAccentColor;
        final currentAccentName =
            ThemeConfig.accentNames[currentAccent] ?? currentAccent.name;
        const showDesktopAcrylicControl =
            DesignSystemConfig.enableDesktopAcrylicWindowBackground;

        return CbExpander(
          expanded: _isThemeExpanded,
          onExpansionChanged: (expanded) => _isThemeExpanded = expanded,
          leading: const Icon(PhosphorIconsLight.palette),
          title: Text(AppLocalizations.of(context)!.theme),
          subtitle: Text('$currentThemeName • Accent: $currentAccentName'),
          children: [
            RadioGroup<AppThemeType>(
              groupValue: currentTheme,
              onChanged: (value) {
                if (value == null) return;
                context.read<ThemeProvider>().setTheme(value);
              },
              child: Column(
                children: [
                  for (final themeType in AppThemeType.values)
                    _buildRadioOption<AppThemeType>(
                      value: themeType,
                      title: Text(
                        ThemeConfig.themeNames[themeType] ?? themeType.name,
                      ),
                    ),
                ],
              ),
            ),
            _buildAccentColorControl(themeProvider),
            _buildFontColorControl(themeProvider),
            _buildUiFontControl(themeProvider),
            if (showDesktopAcrylicControl) ...[
              _buildBackdropModeControl(themeProvider),
              const DesktopBackdropStrengthControl(),
            ],
          ],
        );
      },
    );
  }

  Widget _buildAccentColorControl(ThemeProvider themeProvider) {
    final selectedAccent = themeProvider.currentAccentColor;
    final selectedAccentName =
        ThemeConfig.accentNames[selectedAccent] ?? selectedAccent.name;
    final accents = ThemeConfig.accentSeedColors.entries.toList(
      growable: false,
    );
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.accentColor,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.currentAccentColor(selectedAccentName),
            style: TextStyle(
              fontSize: 12,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: accents
                .map((entry) {
                  final accent = entry.key;
                  final color = entry.value;
                  final isSelected = accent == selectedAccent;
                  return CbColorSwatch(
                    color: color,
                    selected: isSelected,
                    tooltip: ThemeConfig.accentNames[accent] ?? accent.name,
                    onPressed: () =>
                        context.read<ThemeProvider>().setAccentColor(accent),
                  );
                })
                .toList(growable: false),
          ),
        ],
      ),
    );
  }

  Widget _buildFontColorControl(ThemeProvider themeProvider) {
    final selectedFont = themeProvider.currentFontColor;
    final selectedFontName =
        ThemeConfig.fontColorNames[selectedFont] ?? selectedFont.name;
    final fonts = AppFontColor.values.toList(growable: false);
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final currentAccent = themeProvider.currentAccentColor;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.fontColor,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.currentFontColor(selectedFontName),
            style: TextStyle(
              fontSize: 12,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: fonts
                .map((fontColor) {
                  final isSelected = fontColor == selectedFont;
                  final letterColor = ThemeConfig.fontColorSwatch(
                    fontColor,
                    brightness: theme.brightness,
                    accentColor: currentAccent,
                    fallback: theme.colorScheme.onSurface,
                  );
                  return CbColorSwatch.glyph(
                    selected: isSelected,
                    tooltip:
                        ThemeConfig.fontColorNames[fontColor] ?? fontColor.name,
                    onPressed: () =>
                        context.read<ThemeProvider>().setFontColor(fontColor),
                    child: Text(
                      'A',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: letterColor,
                        height: 1,
                      ),
                    ),
                  );
                })
                .toList(growable: false),
          ),
        ],
      ),
    );
  }

  Widget _buildUiFontControl(ThemeProvider themeProvider) {
    final selected = themeProvider.currentUiFont;
    final selectedName =
        AppUiFontConfig.displayNames[selected] ?? selected.name;
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.uiFont,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.currentUiFont(selectedName),
            style: TextStyle(
              fontSize: 12,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.uiFontUnicodeHint,
            style: TextStyle(
              fontSize: 11,
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.85),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: AppUiFont.values
                .map((font) {
                  final isSelected = font == selected;
                  final name = AppUiFontConfig.displayNames[font] ?? font.name;
                  return CbSurface(
                    onPressed: () =>
                        context.read<ThemeProvider>().setUiFont(font),
                    selected: isSelected,
                    radius: 12,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    tooltip: name,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          name,
                          style: AppUiFontConfig.previewStyle(font).copyWith(
                            color: theme.colorScheme.onSurface,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          AppUiFontConfig.previewSample,
                          style: AppUiFontConfig.previewStyle(
                            font,
                            fontSize: 12,
                          ).copyWith(color: theme.colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  );
                })
                .toList(growable: false),
          ),
        ],
      ),
    );
  }

  Widget _buildBackdropModeControl(ThemeProvider themeProvider) {
    final theme = Theme.of(context);
    final mode = themeProvider.backdropMode;
    final imagePath = themeProvider.backdropImagePath;
    final l10n = AppLocalizations.of(context)!;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.backdropMode,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            mode == AcrylicBackdropMode.wallpaper
                ? l10n.backdropModeWallpaperDescription
                : themeProvider.usesMacosGlass
                ? l10n.backdropModeGlassDescription
                : l10n.backdropModeDynamicDescription,
            style: TextStyle(
              fontSize: 12,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _buildModeChip(
                label: themeProvider.usesMacosGlass
                    ? l10n.backdropModeGlass
                    : l10n.backdropModeDynamic,
                icon: PhosphorIconsLight.monitor,
                isSelected: mode == AcrylicBackdropMode.dynamic,
                onTap: () =>
                    themeProvider.setBackdropMode(AcrylicBackdropMode.dynamic),
              ),
              const SizedBox(width: 8),
              _buildModeChip(
                label: l10n.backdropModeWallpaper,
                icon: PhosphorIconsLight.image,
                isSelected: mode == AcrylicBackdropMode.wallpaper,
                onTap: () => themeProvider.setBackdropMode(
                  AcrylicBackdropMode.wallpaper,
                ),
              ),
            ],
          ),
          if (mode == AcrylicBackdropMode.wallpaper) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    imagePath != null && imagePath.isNotEmpty
                        ? imagePath.split(Platform.pathSeparator).last
                        : l10n.noSystemWallpaperDetected,
                    style: TextStyle(
                      fontSize: 12,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 30,
                  child: OutlinedButton.icon(
                    onPressed: () => themeProvider.refreshSystemWallpaper(),
                    icon: const Icon(
                      PhosphorIconsLight.arrowsClockwise,
                      size: 14,
                    ),
                    label: Text(
                      l10n.refresh,
                      style: const TextStyle(fontSize: 12),
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  height: 30,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await FilePicker.pickFile(
                        type: FileType.image,
                      );
                      if (picked?.path != null) {
                        await themeProvider.setBackdropImagePath(picked!.path);
                      }
                    },
                    icon: const Icon(PhosphorIconsLight.folderOpen, size: 14),
                    label: Text(
                      l10n.customBackdropImage,
                      style: const TextStyle(fontSize: 12),
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                  ),
                ),
              ],
            ),
            if (imagePath != null && imagePath.isNotEmpty) ...[
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  height: 80,
                  width: double.infinity,
                  child: Image.file(
                    File(imagePath),
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Container(
                      color: theme.colorScheme.errorContainer,
                      alignment: Alignment.center,
                      child: Text(
                        l10n.backdropImageNotFound,
                        style: TextStyle(
                          fontSize: 11,
                          color: theme.colorScheme.onErrorContainer,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildModeChip({
    required String label,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    return CbSurface(
      onPressed: onTap,
      selected: isSelected,
      radius: 20,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 16,
            color: isSelected
                ? theme.colorScheme.primary
                : theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
              color: isSelected
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLanguageCollapseTile() {
    final l10n = AppLocalizations.of(context)!;

    // Each language is listed by its own name so it can be found without
    // reading the current one; the localized names stay searchable.
    String keywordsFor(String code) => switch (code) {
      LanguageController.vietnamese =>
        'vi vietnamese ${l10n.vietnameseLanguage} viet nam',
      LanguageController.turkish => 'tr turkish ${l10n.turkishLanguage} turkce',
      LanguageController.chinese =>
        'zh chinese ${l10n.chineseLanguage} 中文 汉语 trung quoc china',
      _ => 'en english ${l10n.englishLanguage}',
    };

    return _buildCompactSettingTile(
      title: l10n.language,
      subtitle: l10n.selectLanguage,
      icon: PhosphorIconsLight.globe,
      trailing: CbSelect<String>(
        width: 200,
        value: _currentLanguageCode,
        onChanged: _updateLanguage,
        searchable: true,
        searchPlaceholder: l10n.search,
        searchEmptyText: l10n.albumNoMatchingResults,
        searchIcon: PhosphorIconsLight.magnifyingGlass,
        items: [
          for (final code in _languageController.supportedLanguages)
            CbSelectItem(
              value: code,
              label: _languageController.getLanguageName(code),
              keywords: keywordsFor(code),
            ),
        ],
      ),
    );
  }

  /// One choice inside a [RadioGroup]: the flat Fluent radio from the theme
  /// and its label, on a row that takes the hover fill.
  Widget _buildRadioOption<T>({required T value, required Widget title}) {
    return RadioListTile<T>(
      value: value,
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: CbSpacing.md),
      title: title,
    );
  }
}

class _DirectoryStats {
  final int fileCount;
  final int totalBytes;

  const _DirectoryStats({required this.fileCount, required this.totalBytes});
}
