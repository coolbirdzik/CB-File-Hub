import 'dart:async';
import 'dart:io';
import 'dart:convert';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/foundation.dart' show listEquals, setEquals;
import 'package:flutter/services.dart';
import '../../../bloc/selection/selection.dart';

import 'package:file_picker/file_picker.dart';
import 'package:cb_file_manager/helpers/files/directory_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../config/languages/app_localizations.dart';
import '../../../core/service_locator.dart';
import '../../../design_system/cb_design_system.dart';
import '../../../helpers/core/search_request_guard.dart';
import '../../../helpers/core/user_preferences.dart';
import '../../../helpers/tags/tag_manager.dart';
import '../../../services/torrent/torrent_repository.dart';
import '../../../services/torrent/torrent_sort.dart';
import '../../../services/torrent/torrent_entry.dart';
import '../../../services/torrent/magnet_link.dart';
import '../../../services/torrent/torrent_import_confirmation.dart';
import '../../../services/torrent/torrent_service.dart';
import '../../../services/torrent/torrent_background_receiver.dart';
import '../../../services/torrent/torrent_source_discovery.dart';
import '../../../services/windowing/torrent_options_window_service.dart';
import '../../../services/windowing/desktop_windowing_service.dart';
import '../../../helpers/files/windows_app_icon.dart';
import '../../../helpers/files/file_icon_helper.dart';
import '../../components/common/app_toast.dart';
import '../../components/common/browser_like_file_surface.dart';
import '../../components/common/file_entry_presentation.dart';
import '../../components/common/file_details_columns.dart';
import 'torrent_details_columns.dart';
import 'torrent_download_dialog.dart';
import 'torrent_error_dialog.dart';
import 'torrent_files_pane.dart';
import 'torrent_link_dialog.dart';
import 'torrent_client_import_dialog.dart';
import 'torrent_move_confirmation_dialog.dart';
import 'qbittorrent_import_dialog.dart';
import '../../../services/torrent/qbittorrent_backup_importer.dart';
import '../../components/common/shared_file_context_menu.dart';
import '../../components/common/breadcrumb_address_bar.dart';
import '../../tab_manager/components/navigation_bar.dart';
import '../../tab_manager/core/tab_manager.dart';
import '../../tab_manager/core/tabbed_folder/tabbed_folder_drag_selection_controller.dart';
import '../../tab_manager/core/tabbed_folder/tabbed_folder_keyboard_controller.dart';
import '../../widgets/file_list_view_builder.dart';
import '../../widgets/file_tree_view.dart';
import '../../widgets/miller_columns_view.dart';
import '../../widgets/selection_summary_tooltip.dart';
import '../../widgets/slim_progress_bar.dart';
import '../../controllers/file_operations_handler.dart';
import '../../components/common/shared_action_bar.dart';
import '../../utils/grid_zoom_constraints.dart';
import '../folder_list/folder_list_state.dart';
import '../folder_list/folder_list_bloc.dart';
import '../folder_list/folder_list_event.dart';
import '../../tab_manager/components/search_bar.dart' as tab_components;
import '../../tab_manager/components/tag_dialogs.dart' as tag_dialogs;
import '../../utils/view_mode_spectrum.dart';

class TorrentScreen extends StatefulWidget {
  final String tabId;
  final TorrentService? service;
  final String? initialSource;
  final UserPreferences? userPreferences;
  const TorrentScreen({
    super.key,
    required this.tabId,
    this.service,
    this.initialSource,
    this.userPreferences,
  });
  @override
  State<TorrentScreen> createState() => _TorrentScreenState();
}

class _TorrentScreenState extends State<TorrentScreen> {
  late final _service = widget.service ?? locator<TorrentService>();
  final _requests = SearchRequestGuard();
  final _focus = FocusNode();
  final _address = TextEditingController(text: '#torrents');
  final _selection = SelectionBloc();
  final _operations = FolderListBloc();
  late final _drag = TabbedFolderDragSelectionController(
    selectionBloc: _selection,
  );
  final _previewWidth = ValueNotifier<double>(320);
  final _scroll = ScrollController();
  final _toolbarScroll = ScrollController();
  final _browserActionsScroll = ScrollController();
  bool _importing = false;
  TabbedFolderKeyboardController? _keyboard;
  ColumnVisibility _columns = const ColumnVisibility();
  Set<String> _torrentColumns = Set.of(TorrentDetailsColumns.defaults);
  bool _previewVisible = false;
  bool _filesPaneVisible = true;
  double _filesPaneHeight = 220;
  bool _showFileTags = false;
  Map<String, List<String>> _fileTags = {};
  StreamSubscription<String>? _tagChanges;
  StreamSubscription<TabManagerState>? _tabChanges;
  late final TabManagerBloc _tabBloc;
  bool _openingSources = false;
  int? _crossAxisCount;
  SharedPreferences? _preferences;
  String _query = '';
  bool _showSearch = false, _useRegex = false;
  ViewMode _viewMode = ViewMode.list;
  SortOption _sort = SortOption.dateDesc;
  TorrentSort? _detailSort;
  int _zoom = UserPreferences.defaultGridZoomLevel;
  static const _viewModes = {
    ViewMode.list,
    ViewMode.tiles,
    ViewMode.grid,
    ViewMode.details,
    ViewMode.tree,
    ViewMode.columns,
  };
  TorrentPage _data = const TorrentPage([], 0);
  List<File> _listedFiles = const [];
  Set<String> _listedPaths = {};
  Map<String, TorrentEntry> _entriesByPath = {};
  Map<String, String> _namesByPath = {};
  Map<String, FileStat> _statsByPath = {};
  Set<String> _virtualPaths = {};
  int _tagEpoch = 0;
  String? _error;
  Future<void> _errorDialogs = Future<void>.value();
  final _queuedErrors = <String>{};
  final _taskErrors = <String, String>{};
  String? _lastServiceError, _lastLoadError;
  bool _storageBusy = false;
  String _status = '', _category = '';
  bool _ready = false, _loading = true;
  bool _fetching = false;
  static const _batchSize = 80;
  static const _loadAheadDistance = 400.0;
  int _visibleLimit = _batchSize;
  bool _loadMoreScheduled = false;
  ScrollableState? _resultsScrollable;
  Timer? _debounce, _refresh;
  AppLocalizations get l => AppLocalizations.of(context)!;
  bool get _desktop =>
      Platform.isWindows || Platform.isLinux || Platform.isMacOS;
  static const _minFilesPaneHeight = 96.0;

  @override
  void initState() {
    super.initState();
    _tabBloc = context.read<TabManagerBloc>();
    _tabChanges = _tabBloc.stream.listen((_) => _schedulePendingSources());
    _service.addListener(_changed);
    if (TorrentOptionsWindowService.isSupported) {
      unawaited(TorrentOptionsWindowService.instance.warmUpIfNeeded());
    }
    _tagChanges = TagManager.onTagChanged.listen((_) {
      if (_showFileTags) _changed();
    });
    unawaited(_initialize());
  }

  Future<void> _initialize() => _run(() async {
    final prefs = _preferences = await SharedPreferences.getInstance();
    final defaults = widget.userPreferences ?? UserPreferences.instance;
    final defaultView = await defaults.getViewMode();
    final defaultColumns = await defaults.getColumnVisibility();
    _showFileTags = await defaults.getShowFileTags();
    final defaultZoom = await defaults.getGridZoomLevel();
    if (!mounted) return;
    _viewMode = _viewModes.firstWhere(
      (v) => v.name == prefs.getString('torrent.viewMode'),
      orElse: () =>
          _viewModes.contains(defaultView) ? defaultView : ViewMode.list,
    );
    _sort = TorrentRepository.sortOptions.firstWhere(
      (s) => s.name == prefs.getString('torrent.browserSortOption'),
      orElse: () => SortOption.dateDesc,
    );
    final sortField = prefs.getString('torrent.detailSortField');
    _detailSort = TorrentSort.expressions.containsKey(sortField)
        ? TorrentSort(
            sortField!,
            ascending: prefs.getBool('torrent.detailSortAscending') ?? true,
          )
        : null;
    _zoom = (prefs.getInt('torrent.gridZoom') ?? defaultZoom).clamp(
      UserPreferences.minGridZoomLevel,
      UserPreferences.maxGridZoomLevel,
    );
    final savedColumns = prefs.getString('torrent.columns');
    _columns = savedColumns == null
        ? defaultColumns
        : ColumnVisibility.fromMap(
            jsonDecode(savedColumns) as Map<String, dynamic>,
          );
    _previewVisible = prefs.getBool('torrent.preview') ?? false;
    _filesPaneVisible = prefs.getBool('torrent.filesPane') ?? true;
    _filesPaneHeight = (prefs.getDouble('torrent.filesPaneHeight') ?? 220)
        .clamp(_minFilesPaneHeight, 2000)
        .toDouble();
    _torrentColumns =
        (prefs.getStringList('torrent.detailColumns') ??
                TorrentDetailsColumns.defaults.toList())
            .toSet();
    await _service.initialize();
    if (!mounted) return;
    // Downloads run in the window whose torrent tab was opened last.
    unawaited(_service.claimEngine());
    setState(() => _ready = true);
    _checkServiceError();
    // Opening an association must not wait for the library query.
    unawaited(_load());
    _schedulePendingSources();
    if (mounted && widget.initialSource != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_openSource(widget.initialSource!));
      });
    }
  });

  void _schedulePendingSources() {
    if (!mounted || !_ready || _openingSources) return;
    final tab = _tabBloc.state.tabs
        .where((tab) => tab.id == widget.tabId)
        .firstOrNull;
    if (tab == null || tab.pendingTorrentSources.isEmpty) return;
    _openingSources = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        while (mounted) {
          final tab = _tabBloc.state.tabs
              .where((tab) => tab.id == widget.tabId)
              .firstOrNull;
          if (tab == null || tab.pendingTorrentSources.isEmpty) break;
          final request = tab.pendingTorrentSources.first;
          // Acknowledge before opening the dialog. New requests stay queued
          // while the user chooses a destination or confirms a merge.
          final acknowledged = _tabBloc.stream.firstWhere(
            (state) =>
                !(state.tabs
                        .where((tab) => tab.id == widget.tabId)
                        .firstOrNull
                        ?.pendingTorrentSources
                        .contains(request) ??
                    false),
          );
          _tabBloc.add(ConsumeTorrentSource(widget.tabId, request));
          await acknowledged;
          if (mounted) await _openSource(request.source);
        }
      } finally {
        _openingSources = false;
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _resetVisibleLimit() {
    _visibleLimit = _batchSize;
    final scrollable = _resultsScrollable;
    if (scrollable != null && scrollable.mounted) {
      scrollable.position.jumpTo(0);
    }
  }

  void _queryChanged(String query) {
    setState(() {
      _query = query;
      _loading = true;
    });
    _resetVisibleLimit();
    _clearSelection();
    _debounce?.cancel();
    // Immediately invalidate earlier requests, including during debounce.
    _requests.invalidate();
    final delay = query.isEmpty
        ? Duration.zero
        : Duration(milliseconds: _useRegex ? 160 : 90);
    _debounce = Timer(delay, () => unawaited(_load()));
  }

  void _openSearch() {
    setState(() => _showSearch = true);
    _focus.requestFocus();
  }

  void _closeSearch() {
    _debounce?.cancel();
    setState(() {
      _showSearch = false;
      _useRegex = false;
      _query = '';
    });
    _resetVisibleLimit();
    unawaited(_load());
  }

  void _setSort(SortOption sort) {
    setState(() {
      _sort = sort;
      _detailSort = null;
    });
    _resetVisibleLimit();
    unawaited(_preferences?.setString('torrent.browserSortOption', sort.name));
    unawaited(_preferences?.remove('torrent.detailSortField'));
    unawaited(_load());
  }

  void _setDetailSort(String field) {
    final sort = TorrentSort(
      field,
      ascending: _detailSort?.field == field ? !_detailSort!.ascending : true,
    );
    setState(() {
      _detailSort = sort;
    });
    _resetVisibleLimit();
    unawaited(_preferences?.setString('torrent.detailSortField', field));
    unawaited(
      _preferences?.setBool('torrent.detailSortAscending', sort.ascending),
    );
    unawaited(_load());
  }

  Widget _sortMenu() => PopupMenuButton<Object>(
    popUpAnimationStyle: CbPopoverTransition.menuStyleOf(context),
    key: const ValueKey('shared-sort-menu'),
    icon: const Icon(PhosphorIconsLight.sortAscending),
    tooltip: l.sortByTooltip,
    offset: const Offset(0, 50),
    onSelected: (value) =>
        value is SortOption ? _setSort(value) : _setDetailSort(value as String),
    itemBuilder: (context) => [
      ...SharedActionBar.buildSortMenuItems(
        context,
        _detailSort == null ? _sort : null,
        TorrentRepository.sortOptions,
      ),
      const PopupMenuDivider(),
      for (final field in TorrentSort.expressions.keys)
        PopupMenuItem<Object>(
          key: ValueKey('torrent-sort-$field'),
          value: field,
          child: Row(
            children: [
              Expanded(child: Text(l.torrentColumn(field))),
              if (_detailSort?.field == field)
                Icon(
                  _detailSort!.ascending
                      ? PhosphorIconsLight.arrowUp
                      : PhosphorIconsLight.arrowDown,
                  size: 18,
                ),
            ],
          ),
        ),
    ],
  );

  void _setView(ViewMode mode) {
    if (!_viewModes.contains(mode)) return;
    _drag.clearItemPositions();
    setState(() => _viewMode = mode);
    unawaited(_preferences?.setString('torrent.viewMode', mode.name));
  }

  void _setZoom(int zoom) {
    setState(
      () => _zoom = zoom.clamp(
        UserPreferences.minGridZoomLevel,
        UserPreferences.maxGridZoomLevel,
      ),
    );
    unawaited(_preferences?.setInt('torrent.gridZoom', _zoom));
  }

  void _scaleView(int delta) {
    final result = ViewModeSpectrum.step(
      currentMode: _viewMode,
      currentZoom: _zoom,
      supported: _viewModes,
      delta: delta,
      maxZoom: GridZoomConstraints.maxGridSizeForContext(context),
    );
    _setView(result.mode);
    _setZoom(result.gridZoomLevel);
  }

  void _changed() {
    if (!mounted || !_ready) return;
    _checkServiceError();
    setState(() {});
    // Scan progress must not re-query the library every 700 ms.
    // F5 and explicit scans refresh the list after importing.
    if (_service.scan.running || _importing) return;
    _scheduleRefresh();
  }

  void _scheduleRefresh() {
    _refresh ??= Timer(const Duration(milliseconds: 700), () {
      _refresh = null;
      if (!mounted || _service.scan.running || _importing) return;
      // Download notifications must not invalidate an in-flight user search.
      final scrollable = _resultsScrollable;
      if (_loading ||
          _fetching ||
          (_debounce?.isActive ?? false) ||
          (scrollable != null &&
              scrollable.mounted &&
              scrollable.position.isScrollingNotifier.value)) {
        _scheduleRefresh();
        return;
      }
      unawaited(_load(background: true));
    });
  }

  void _checkServiceError() {
    final error = _service.lastError;
    if (error != null &&
        error != _lastServiceError &&
        !_service.receiveInBackground) {
      unawaited(_reportError(error));
    }
    _lastServiceError = error;
  }

  Future<void> _reportError(
    Object error, {
    StackTrace? stack,
    String? source,
    TorrentEntry? entry,
  }) async {
    final key = '${entry?.hash ?? source ?? ''}: $error';
    if (!mounted || !_queuedErrors.add(key)) return;
    final report = [
      'CB File Hub - Torrent',
      'Time: ${DateTime.now().toIso8601String()}',
      'Platform: ${Platform.operatingSystem}',
      if (source != null) 'Source: $source',
      if (entry != null) ...[
        'Torrent: ${entry.name}',
        'Info hash: ${entry.hash}',
        'Torrent file: ${entry.torrentPath}',
        if (entry.downloadDir != null) 'Destination: ${entry.downloadDir}',
      ],
      '',
      '$error',
      if (stack != null) '\n$stack',
    ].join('\n');
    final previous = _errorDialogs;
    final done = Completer<void>();
    _errorDialogs = done.future;
    try {
      await previous;
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => TorrentErrorDialog(report: report),
      );
    } finally {
      _queuedErrors.remove(key);
      done.complete();
    }
  }

  Future<void> _run(
    Future<void> Function() action, {
    String? source,
    TorrentEntry? entry,
  }) async {
    if (mounted) setState(() => _error = null);
    try {
      await action();
    } on TorrentImportCancelled {
      // Declining a duplicate merge leaves the library and download intent alone.
    } catch (e, stack) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
        await _reportError(e, stack: stack, source: source, entry: entry);
      }
    }
  }

  Future<void> _load({bool background = false, bool append = false}) async {
    if (!_ready) return;
    if (!append) {
      _debounce?.cancel();
      _refresh?.cancel();
      _refresh = null;
    }
    final generation = _requests.begin();
    _fetching = true;
    if (!background && !append && mounted) setState(() => _loading = true);
    Future<TorrentPage> queryPage(
      int limit, {
      int offset = 0,
      String? expectedPrefix,
    }) => _service.repository.page(
      limit: limit,
      offset: offset,
      allowLargeResult: true,
      expectedPrefix: expectedPrefix,
      query: _query,
      sort: _sort,
      detailSort: _detailSort,
      useRegex: _useRegex,
      isCancelled: () => !_requests.isCurrent(generation),
      status: _status.isEmpty ? null : _status,
      category: _category.isEmpty ? null : _category,
    );
    try {
      final revision = _data.newestRevision;
      TorrentPage? next;
      if (append && revision != null) {
        next = await _service.repository.nextNewestPage(
          after: _data.entries.last,
          revision: revision,
          total: _data.total,
          limit: _batchSize,
        );
        if (!mounted || !_requests.isCurrent(generation)) return;
      }
      var result =
          next ??
          await (append
              ? queryPage(
                  _batchSize,
                  offset: _data.entries.length,
                  expectedPrefix: _data.entries
                      .map((entry) => entry.hash)
                      .join(','),
                )
              : queryPage(_visibleLimit));
      if (!mounted || !_requests.isCurrent(generation)) return;
      final canAppend = append && result.prefixMatches;
      if (append && !canAppend) {
        // Active downloads and imports can reorder the previous results.
        result = await queryPage(_visibleLimit);
        if (!mounted || !_requests.isCurrent(generation)) return;
      }
      if (!append && result.entries.isNotEmpty) {
        // Native icons must not hold up the index or the refresh spinner.
        unawaited(
          Future.wait([
            for (final size in [20, 24, 48])
              FileIconHelper.warmExtensionIcons({'.torrent'}, size: size),
          ]).then((_) {
            if (mounted && _requests.isCurrent(generation)) setState(() {});
          }),
        );
      }
      final changedEntries = result.entries;
      setState(() {
        _updateListedFiles(changedEntries, append: canAppend);
        if (canAppend) {
          _data = TorrentPage(
            [..._data.entries, ...changedEntries],
            result.total,
            libraryTotal: result.libraryTotal,
            newestRevision: result.newestRevision,
          );
        } else {
          _data = result;
          _fileTags = {};
          _tagEpoch++;
          _drag.clearItemPositions();
        }
        _loading = false;
        _error = null;
      });
      _lastLoadError = null;
      if (_showFileTags) unawaited(_loadPageTags(changedEntries, _tagEpoch));
      for (final entry in changedEntries) {
        final error = entry.status == 'error' ? entry.error : null;
        if (error == null || error.isEmpty) {
          _taskErrors.remove(entry.hash);
        } else if (_taskErrors[entry.hash] != error) {
          _taskErrors[entry.hash] = error;
          if (!_service.receiveInBackground) {
            unawaited(_reportError(error, entry: entry));
          }
        }
      }
      if (!canAppend && _selection.state.selectedCount > 0) {
        if (_remapFetchedMagnets(
          changedEntries,
          _listedPaths,
        ).any((path) => !_listedPaths.contains(path))) {
          _clearSelection();
        }
      }
    } catch (e, stack) {
      if (mounted && _requests.isCurrent(generation)) {
        _fetching = false;
        setState(() {
          _error = '$e';
          _loading = false;
        });
        if (_lastLoadError != '$e') {
          _lastLoadError = '$e';
          if (!_service.receiveInBackground) {
            await _reportError(e, stack: stack);
          }
        }
      }
    } finally {
      if (_requests.isCurrent(generation)) {
        _fetching = false;
        final scrollable = _resultsScrollable;
        if (mounted && scrollable != null && scrollable.mounted) {
          _scheduleLoadMore(scrollable);
        }
      }
    }
  }

  Future<void> _loadPageTags(List<TorrentEntry> entries, int epoch) async {
    final paths = entries
        .map(_filePath)
        .where((path) => !path.startsWith('#torrents/'))
        .toList();
    if (paths.isEmpty) return;
    try {
      final tags = await TagManager.getTagsForFiles(paths);
      if (mounted && _tagEpoch == epoch && tags.isNotEmpty) {
        setState(() => _fileTags = {..._fileTags, ...tags});
      }
    } catch (error) {
      debugPrint('Failed to load torrent tags: $error');
    }
  }

  Future<bool> _storageReady() async {
    if (_service.storageMode == 'index' || _service.libraryDirectory != null) {
      return true;
    }
    final dir = await pickDirectoryPath(dialogTitle: l.torrentStorage);
    if (dir == null) return false;
    if (_service.storageMode == 'move') {
      final plan = await _service.previewMove(destination: dir);
      if (!mounted || !await confirmTorrentMove(context, plan)) return false;
      await _service.setLibraryDirectory(dir, approvedMove: plan);
    } else {
      await _service.setLibraryDirectory(dir);
    }
    return true;
  }

  /// Settings start from what is on disk: another window may have saved
  /// newer values than this window cached.
  Future<void> _openSettings() async {
    await _service.reloadPreferences();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: context.cbColors.scrim,
      builder: (_) => _TorrentSettingsDialog(service: _service),
    );
  }

  /// Opens the Organize tool, then applies the chosen mode and folder. The
  /// work runs on the page so its scan progress stays visible.
  Future<void> _openOrganizeTool() async {
    if (_storageBusy) return;
    await _service.reloadPreferences();
    if (!mounted) return;
    final choice = await showDialog<({String mode, String? folder})>(
      context: context,
      barrierDismissible: false,
      barrierColor: context.cbColors.scrim,
      builder: (_) => _TorrentOrganizeDialog(
        mode: _service.storageMode,
        folder: _service.libraryDirectory,
      ),
    );
    if (choice == null || !mounted) return;
    setState(() => _storageBusy = true);
    try {
      await _run(() => _applyStorage(choice.mode, choice.folder));
    } finally {
      if (mounted) setState(() => _storageBusy = false);
    }
  }

  Future<void> _applyStorage(String mode, String? folder) async {
    final current = _service.storageMode;
    final currentFolder = _service.libraryDirectory;
    if (mode == 'index') {
      if (current != 'index') await _service.setStorageMode('index');
      return;
    }
    if (folder == null) throw StateError(l.torrentNoStorage);
    final changed =
        currentFolder == null ||
        !p.equals(p.normalize(p.absolute(folder)), currentFolder);
    if (mode == 'move') {
      final plan = await _service.previewMove(destination: folder);
      if (!mounted || !await confirmTorrentMove(context, plan)) return;
      if (current != 'move') {
        await _service.setStorageMode('move', approvedMove: plan);
      } else if (changed) {
        await _service.setLibraryDirectory(folder, approvedMove: plan);
      } else {
        await _service.organizeLibrary(approvedMove: plan);
      }
      return;
    }
    // Copy: whichever call switches mode or folder last also organizes.
    if (current == 'copy') {
      if (changed) {
        await _service.setLibraryDirectory(folder);
      } else {
        await _service.organizeLibrary();
      }
    } else if (current == 'index') {
      if (changed) await _service.setLibraryDirectory(folder);
      await _service.setStorageMode('copy');
    } else {
      await _service.setStorageMode('copy');
      if (changed) await _service.setLibraryDirectory(folder);
    }
  }

  /// Storage and scan information in the torrent command row.
  Widget _storageBar() {
    final c = context.cbColors;
    final mode = _service.storageMode;
    final folder = mode == 'index' ? null : _service.libraryDirectory;
    final modeLabel = l.torrentStorageMode(mode);
    final location =
        folder ?? (mode == 'index' ? modeLabel : l.torrentNoStorage);
    final scan = _service.scan;
    final showScan = scan.running || scan.imported > 0 || scan.failed > 0;
    final style = CbTypography.caption.copyWith(color: c.textSecondary);
    final linkColor = Theme.of(context).colorScheme.primary;
    final locationLabel = Text(
      location,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style.copyWith(
        color: folder != null
            ? linkColor
            : mode != 'index'
            ? c.status.warning
            : null,
        decoration: folder != null ? TextDecoration.underline : null,
        decorationColor: linkColor,
      ),
    );
    return SizedBox(
      key: const ValueKey('torrent-storage-bar'),
      width: showScan ? 330 : (folder == null && mode == 'index' ? 120 : 220),
      child: Row(
        spacing: CbSpacing.sm,
        children: [
          Icon(
            PhosphorIconsLight.folderSimple,
            size: CbSizes.iconSm,
            color: c.textSecondary,
          ),
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: CbTooltip(
                message: folder == null ? location : '$modeLabel\n$folder',
                child: folder == null
                    ? locationLabel
                    : InkWell(
                        key: const ValueKey('torrent-storage-folder'),
                        borderRadius: BorderRadius.circular(CbRadii.xs),
                        onTap: () => _run(() async {
                          await OpenFilex.open(folder);
                        }),
                        child: locationLabel,
                      ),
              ),
            ),
          ),
          if (showScan) Expanded(flex: 2, child: _scanProgress(scan)),
          if (scan.running)
            CbButton.icon(
              icon: PhosphorIconsLight.x,
              tooltip: l.cancel,
              size: CbButtonSize.sm,
              onPressed: _service.cancelScan,
            ),
          if (scan.failed > 0)
            CbButton.icon(
              icon: PhosphorIconsLight.warning,
              tooltip: l.torrentScanLog,
              size: CbButtonSize.sm,
              onPressed: () => _run(() async {
                await OpenFilex.open(_service.scanLogPath);
              }),
            ),
        ],
      ),
    );
  }

  Future<void> _import() => _run(() async {
    if (!await _storageReady() || !mounted) return;
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['torrent'],
      windowsOptions: const WindowsOptions(lockParentWindow: true),
    );
    if (files.isEmpty) return;
    final paths = files.map((file) => file.path).whereType<String>().toList();
    if (paths.length == 1) {
      await _openSource(paths.single);
      return;
    }
    await _service.importFiles(paths, onDuplicate: _confirmMerge);
    await _load();
  });

  Future<void> _scanFolder() => _run(() async {
    if (!await _storageReady() || !mounted) return;
    final dir = await pickDirectoryPath(dialogTitle: l.torrentScanFolder);
    if (dir == null) return;
    await _service.setScanRoots([..._service.scanRoots, dir]);
    await _service.scanDirectories([dir]);
    await _load();
  });

  Future<void> _openSource(String source) => _run(() async {
    // Another app window may have changed how torrents open since this one
    // cached its settings; decide with what is on disk now.
    await _service.reloadPreferences();
    if (!mounted) return;
    if (_service.receiveInBackground) {
      await TorrentBackgroundReceiver(_service).receiveSource(source);
      await _load(background: true);
      return;
    }
    if (!source.toLowerCase().startsWith('magnet:') && !await _storageReady()) {
      return;
    }
    final entry = await _service.openSource(source, onDuplicate: _confirmMerge);
    await _showOpenedEntry(entry);
  }, source: source);

  Future<void> _showOpenedEntry(
    TorrentEntry entry, {
    bool existed = false,
  }) async {
    if (!mounted) return;
    if (_service.receiveInBackground) {
      await TorrentBackgroundReceiver(
        _service,
      ).receiveEntry(entry, existed: existed);
      await _load(background: true);
      return;
    }
    final showNewest =
        _query.isEmpty &&
        _status.isEmpty &&
        _category.isEmpty &&
        _sort == SortOption.dateDesc &&
        _detailSort == null;
    // In the default newest-first view, scroll to the new import.
    final loaded = _load().then((_) {
      if (mounted && showNewest && _scroll.hasClients) _scroll.jumpTo(0);
    });
    unawaited(loaded);
    try {
      if (mounted) {
        if (_desktop) {
          await _download(entry, fromOpen: true);
        } else {
          await _details(entry);
        }
      }
    } finally {
      await loaded.then((_) {}, onError: (_) {});
      _announceIfHidden(entry);
    }
  }

  /// Offer to reveal a row outside the loaded results.
  void _announceIfHidden(TorrentEntry entry) {
    if (!mounted || _data.entries.any((item) => item.hash == entry.hash)) {
      return;
    }
    AppToast.show(
      context,
      l.torrentSaved(entry.name),
      icon: PhosphorIconsLight.checkCircle,
      duration: const Duration(seconds: 6),
      actionLabel: l.torrentReveal,
      onAction: () => unawaited(_revealEntry(entry)),
    );
  }

  Future<void> _addLink() => _run(() async {
    await _service.reloadPreferences();
    if (!mounted) return;
    if ((!_service.receiveInBackground && !await _storageReady()) || !mounted) {
      return;
    }
    var existed = false;
    final entry = await showDialog<TorrentEntry>(
      context: context,
      barrierDismissible: false,
      builder: (_) => TorrentLinkDialog(
        onAdd: (source) => _service.openLink(
          source,
          // Background mode merges silently; the notice says it already exists.
          onDuplicate: _service.receiveInBackground
              ? (_) async => existed = true
              : _confirmMerge,
        ),
      ),
    );
    if (entry != null) await _showOpenedEntry(entry, existed: existed);
  });

  Future<bool> _confirmMerge(TorrentEntry existing) async {
    if (!mounted) return false;
    final result = await CbDialog.show<bool>(
      context: context,
      barrierDismissible: false,
      dialog: CbDialog(
        key: const ValueKey('torrent-duplicate-dialog'),
        title: l.torrentDuplicateTitle,
        subtitle: l.torrentDuplicateHint,
        width: 680,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: CbSpacing.md,
          children: [
            SelectableText(existing.name),
            SelectableText(existing.hash),
          ],
        ),
        actions: [
          CbButton(
            key: const ValueKey('torrent-merge-cancel'),
            label: l.cancel,
            onPressed: () =>
                Navigator.of(context, rootNavigator: true).pop(false),
          ),
          CbButton(
            key: const ValueKey('torrent-merge-confirm'),
            label: l.torrentMerge,
            variant: CbButtonVariant.primary,
            onPressed: () =>
                Navigator.of(context, rootNavigator: true).pop(true),
          ),
        ],
      ),
    );
    return result == true;
  }

  Future<void> _revealEntry(TorrentEntry entry) => _run(() async {
    if (!mounted) return;
    final rank = await _service.repository.offsetInNewestOrder(entry.hash);
    if (!mounted || rank == null) return;
    _requests.invalidate();
    setState(() {
      _query = '';
      _showSearch = false;
      _useRegex = false;
      _status = '';
      _category = '';
      _sort = SortOption.dateDesc;
      _detailSort = null;
      _visibleLimit = (rank ~/ _batchSize + 1) * _batchSize;
    });
    _clearSelection();
    await _load();
    if (!mounted) return;
    final index = _data.entries.indexWhere((item) => item.hash == entry.hash);
    if (index < 0) return;
    final path = _filePath(_data.entries[index]);
    _selectFile(path);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final fraction = _data.entries.length < 2
          ? 0.0
          : index / (_data.entries.length - 1);
      _scroll.jumpTo(_scroll.position.maxScrollExtent * fraction);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final itemContext = _keyboard?.itemKeyForPath(path).currentContext;
        if (itemContext != null) Scrollable.ensureVisible(itemContext);
      });
    });
  });

  Future<void> _scanSystem() => _run(() async {
    if (!await _storageReady() || !mounted) return;
    final confirmed = await CbDialog.show<bool>(
      context: context,
      dialog: CbDialog(
        title: l.torrentScanSystem,
        subtitle: l.torrentScanHint,
        actions: [
          CbButton(
            label: l.cancel,
            onPressed: () => Navigator.pop(context, false),
          ),
          CbButton(
            label: l.torrentScanSystem,
            variant: CbButtonVariant.primary,
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final roots = await _service.systemRoots();
    if (roots.isEmpty) throw StateError('No accessible local drives');
    await _service.scanDirectories(roots);
    await _load();
  });

  Future<void> _importQbittorrent() => _run(() async {
    await showDialog<QbittorrentImportResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) => QbittorrentImportDialog(
        initialDestination: _service.qbittorrentImportDirectory,
        logPath: _service.qbittorrentLogPath,
        discover: () async => _service.qbittorrentSources.isNotEmpty
            ? _service.qbittorrentSources
            : await QbittorrentBackupImporter.discoverWindowsRoots(),
        loadPlan: QbittorrentBackupImporter.preview,
        checkCleanup: _service.qbittorrentImporter().checkCleanupAllowed,
        onImport: _service.importQbittorrent,
      ),
    );
    await _load();
  });

  Future<void> _importClient(TorrentClient client) => _run(() async {
    final root = await showDialog<String>(
      context: context,
      builder: (_) => TorrentClientImportDialog(
        client: client.label,
        storageMode: _service.storageMode,
        discover: () => TorrentSourceDiscovery.discoverClient(client),
      ),
    );
    if (root == null || !mounted || !await _storageReady() || !mounted) return;
    await _service.setScanRoots({..._service.scanRoots, root}.toList());
    await _service.scanDirectories([root]);
    await _load();
  });

  Future<void> _download(
    TorrentEntry entry, {
    bool fromOpen = false,
  }) => _run(() async {
    if (fromOpen) {
      await _service.reloadPreferences();
      if (!mounted) return;
    }
    if (fromOpen && _service.receiveInBackground) {
      await TorrentBackgroundReceiver(_service).receiveEntry(entry);
      await _load(background: true);
      return;
    }
    final pending = const [
      'active',
      'waiting',
      'paused',
    ].contains(entry.status);
    final home =
        Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'];
    TorrentDownloadOptions? options;
    if (fromOpen && !_service.showDownloadDialog) {
      // Opening an existing task silently must not pause, resume or restart it.
      if (pending || entry.status == 'complete') return;
      // Same fallback as background receiving: the saved folder, else
      // Downloads, so turning the dialog off is never silently ignored.
      final directory =
          (entry.downloadDir ?? _service.backgroundDownloadDirectory)?.trim();
      if (directory != null && p.isAbsolute(directory)) {
        options = TorrentDownloadOptions(
          p.normalize(directory),
          _service.startDownloadsImmediately,
        );
      }
    }
    if (options == null) {
      final request = TorrentDownloadRequest(
        name: entry.name,
        initialDestination:
            entry.downloadDir ??
            _service.defaultDownloadDirectory ??
            (home == null ? '' : p.join(home, 'Downloads')),
        destinationLocked:
            entry.status == 'active' || entry.status == 'waiting',
        startImmediately: pending
            ? entry.status != 'paused'
            : entry.status == 'complete'
            ? false
            : _service.startDownloadsImmediately,
        language: Localizations.localeOf(context).languageCode,
        dark: Theme.of(context).brightness == Brightness.dark,
        accent: Theme.of(context).colorScheme.primary.toARGB32(),
      );
      options = TorrentOptionsWindowService.isSupported
          ? await TorrentOptionsWindowService.instance.show(request)
          : await showDialog<TorrentDownloadOptions>(
              context: context,
              builder: (_) => TorrentDownloadDialog(
                name: request.name,
                initialDestination: request.initialDestination,
                destinationLocked: request.destinationLocked,
                startImmediately: request.startImmediately,
              ),
            );
    }
    if (options == null || !mounted) return;
    if (TorrentOptionsWindowService.isSupported) {
      // The shell stays usable while the standalone form is open. Re-read its
      // task so changes/removal made in the meantime cannot restart stale work.
      final current = await _service.repository.get(entry.hash);
      if (current == null || !mounted) return;
      entry = current;
    }
    final currentlyPending = const [
      'active',
      'waiting',
      'paused',
    ].contains(entry.status);
    final destinationChanged =
        entry.downloadDir == null ||
        !p.equals(p.normalize(entry.downloadDir!), options.destination);
    if (currentlyPending && !(entry.status == 'paused' && destinationChanged)) {
      if (destinationChanged && entry.status != 'paused') {
        throw StateError(
          'Stop this torrent before choosing a different destination',
        );
      }
      if (options.startImmediately && entry.status == 'paused') {
        await _service.resume(entry);
      } else if (!options.startImmediately && entry.status != 'paused') {
        await _service.pause(entry);
      }
    } else {
      await _service.download(
        entry,
        options.destination,
        startImmediately: options.startImmediately,
      );
    }
    await _service.setDefaultDownloadDirectory(options.destination);
    await _service.setStartDownloadsImmediately(options.startImmediately);
    await _load(background: true);
  }, entry: entry);

  Future<void> _group(TorrentEntry entry) => _run(() async {
    final controller = TextEditingController(text: entry.group);
    try {
      final group = await CbDialog.show<String>(
        context: context,
        dialog: CbDialog(
          title: l.torrentGroup,
          subtitle: entry.name,
          content: CbTextField(
            controller: controller,
            autofocus: true,
            maxLength: 120,
          ),
          actions: [
            CbButton(label: l.cancel, onPressed: () => Navigator.pop(context)),
            CbButton(
              label: l.save,
              variant: CbButtonVariant.primary,
              onPressed: () => Navigator.pop(context, controller.text.trim()),
            ),
          ],
        ),
      );
      if (group != null) {
        await _service.repository.update(entry.hash, {'group_name': group});
        await _load(background: true);
      }
    } finally {
      controller.dispose();
    }
  });

  Future<void> _details(TorrentEntry entry) => _run(() async {
    final sources = await _service.repository.sources(entry.hash);
    if (!mounted) return;
    await CbDialog.show<void>(
      context: context,
      dialog: CbDialog(
        title: entry.name,
        width: 760,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: CbSpacing.xl,
          children: [
            Text(
              '${_entryStatus(entry)} · ${_size(entry.completedBytes)} / ${_size(entry.totalBytes)}'
              ' · ${_size(entry.downloadSpeed)}/s\n'
              '${entry.fileCount} file · ${l.torrentCategory(entry.category)}',
              style: CbTypography.body.copyWith(height: 1.6),
            ),
            _detailField(l.torrentColumn('hash'), entry.hash),
            if (entry.group.isNotEmpty)
              _detailField(l.torrentGroup, entry.group),
            if (entry.torrentPath.isNotEmpty)
              _detailField(l.torrentColumn('torrentFile'), entry.torrentPath),
            if (entry.sourceUris.isNotEmpty)
              _detailField(
                l.torrentColumn('source'),
                entry.sourceUris.join('\n'),
              ),
            if (sources.isNotEmpty)
              _detailField(l.torrentSources, sources.join('\n')),
            if (entry.downloadDir != null)
              _detailField(l.torrentColumn('destination'), entry.downloadDir!),
            if (entry.error != null)
              _detailField(l.torrentColumn('error'), entry.error!),
          ],
        ),
        actions: [
          CbButton(label: l.close, onPressed: () => Navigator.pop(context)),
        ],
      ),
    );
  });

  Widget _detailField(String label, String value) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: CbSpacing.sm,
    children: [
      Text(
        label,
        style: CbTypography.labelSm.copyWith(
          color: context.cbColors.textSecondary,
        ),
      ),
      SelectableText(value, style: CbTypography.body.copyWith(height: 1.6)),
    ],
  );

  Future<void> _remove(TorrentEntry entry) => _run(() async {
    final confirmed = await CbDialog.show<bool>(
      context: context,
      dialog: CbDialog(
        title: l.torrentRemove,
        subtitle: '${entry.name}\n\n${l.torrentRemoveHint}',
        actions: [
          CbButton(
            label: l.cancel,
            onPressed: () => Navigator.pop(context, false),
          ),
          CbButton(
            label: l.torrentRemove,
            variant: CbButtonVariant.danger,
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _service.remove(entry);
      await _load();
    }
  });

  @override
  void dispose() {
    _tabChanges?.cancel();
    _requests.dispose();
    _debounce?.cancel();
    _refresh?.cancel();
    _service.removeListener(_changed);
    unawaited(_tagChanges?.cancel());
    _focus.dispose();
    _address.dispose();
    _scroll.dispose();
    _toolbarScroll.dispose();
    _browserActionsScroll.dispose();
    _previewWidth.dispose();
    _drag.dispose();
    unawaited(_selection.close());
    unawaited(_operations.close());
    super.dispose();
  }

  String _filePath(TorrentEntry entry) => entry.torrentPath.isNotEmpty
      ? entry.torrentPath
      : '#torrents/${entry.hash}.torrent';

  static final _virtualPath = RegExp(r'^#torrents/([0-9a-f]{40})\.torrent$');

  /// A magnet whose metadata was fetched now has a metainfo path instead of
  /// its virtual one. Keep it selected, so the files pane follows it.
  /// Returns every selected path after remapping.
  Iterable<String> _remapFetchedMagnets(
    List<TorrentEntry> entries,
    Set<String> visiblePaths,
  ) {
    final selection = _selection.state;
    if (selection.selectedFilePaths.every(visiblePaths.contains)) {
      return selection.allSelectedPaths;
    }
    final paths = {for (final entry in entries) entry.hash: _filePath(entry)};
    String remap(String path) {
      final hash = _virtualPath.firstMatch(path)?.group(1);
      return hash == null ? path : paths[hash] ?? path;
    }

    final selected = selection.selectedFilePaths.map(remap).toSet();
    if (setEquals(selected, selection.selectedFilePaths)) {
      return selection.allSelectedPaths;
    }
    final last = selection.lastSelectedPath;
    _selection.add(
      SelectItemsInRect(
        folderPaths: const {},
        filePaths: selected,
        lastSelectedPath: last == null ? null : remap(last),
        isCtrlPressed: false,
        isShiftPressed: true,
      ),
    );
    return [...selected, ...selection.selectedFolderPaths];
  }

  /// The files pane follows exactly one selected torrent.
  TorrentEntry? _filesPaneEntry(SelectionState selection) {
    final paths = selection.selectedFilePaths;
    return paths.length == 1 ? _entryForPath(paths.single) : null;
  }

  void _toggleFilesPane() {
    setState(() => _filesPaneVisible = !_filesPaneVisible);
    unawaited(_preferences?.setBool('torrent.filesPane', _filesPaneVisible));
  }

  void _updateListedFiles(List<TorrentEntry> entries, {required bool append}) {
    if (!append) {
      _listedPaths = {};
      _entriesByPath = {};
      _namesByPath = {};
      _statsByPath = {};
      _virtualPaths = {};
    }
    final files = <File>[if (append) ..._listedFiles];
    for (final entry in entries) {
      final path = _filePath(entry);
      files.add(File(path));
      _listedPaths.add(path);
      _entriesByPath.putIfAbsent(path, () => entry);
      _namesByPath[path] = entry.name;
      _statsByPath[path] = _TorrentFileStat(entry);
      if (entry.torrentPath.isEmpty) _virtualPaths.add(path);
    }
    _listedFiles = files;
  }

  TorrentEntry? _entryForPath(String path) => _entriesByPath[path];

  FolderListState _folderState() => FolderListState(
    '#torrents',
    files: _listedFiles,
    viewMode: _viewMode,
    sortOption: _sort,
    gridZoomLevel: _zoom,
    fileStatsCache: _statsByPath,
    fileTags: _fileTags,
  );

  void _clearSelection() {
    _keyboard?.clearFocus();
    _selection.add(ClearSelection());
  }

  void _selectAll() => _selection.add(
    SelectAll(
      allFilePaths: _listedFiles.map((file) => file.path).toList(),
      allFolderPaths: const [],
    ),
  );

  void _selectRange({
    required Set<String> folderPaths,
    required Set<String> filePaths,
    required String lastSelectedPath,
    required bool ctrlSelect,
  }) => _selection.add(
    SelectItemsInRect(
      folderPaths: folderPaths,
      filePaths: filePaths,
      lastSelectedPath: lastSelectedPath,
      isCtrlPressed: ctrlSelect,
      isShiftPressed: true,
    ),
  );

  void _selectFile(
    String path, {
    bool shiftSelect = false,
    bool ctrlSelect = false,
  }) {
    final previous = _selection.state.lastSelectedPath;
    _keyboard?.focusPickedPath(
      path,
      shiftSelect: shiftSelect,
      previousSelectedPath: previous,
    );
    final paths = shiftSelect
        ? _listedFiles.map((file) => file.path).toList()
        : const <String>[];
    // Like Explorer, Shift+click spans from the anchor (the last plain or
    // Ctrl pick), not from the previous Shift+click.
    final anchor = [
      _keyboard?.rangeAnchorPath,
      previous,
    ].firstWhere((p) => p != null && paths.contains(p), orElse: () => null);
    if (shiftSelect && anchor != null && paths.contains(path)) {
      final a = paths.indexOf(anchor), b = paths.indexOf(path);
      _selectRange(
        folderPaths: {},
        filePaths: paths.sublist(a < b ? a : b, (a > b ? a : b) + 1).toSet(),
        lastSelectedPath: path,
        ctrlSelect: ctrlSelect,
      );
    } else {
      // No usable anchor: this pick becomes one, so a stale anchor can't
      // keep turning later Shift+clicks into plain picks.
      if (shiftSelect) _keyboard?.focusPickedPath(path, shiftSelect: false);
      _selection.add(ToggleFileSelection(path, ctrlSelect: ctrlSelect));
    }
  }

  Future<void> _activateFile(File file) async {
    final entry = _entryForPath(file.path);
    if (entry == null) return;
    if (!_desktop) {
      await _details(entry);
    } else {
      await _download(entry, fromOpen: true);
    }
  }

  void _setColumns(ColumnVisibility columns) {
    setState(() => _columns = columns);
    unawaited(
      _preferences?.setString('torrent.columns', jsonEncode(columns.toMap())),
    );
  }

  void _showColumns() => SharedActionBar.showColumnVisibilityDialog(
    context,
    currentVisibility: _columns,
    onApply: _setColumns,
    additionalColumns: {for (final c in _detailsColumns) c.id: c.label},
    visibleAdditionalColumns: _torrentColumns,
    onApplyAdditionalColumns: _setTorrentColumns,
  );

  List<FileDetailsColumn> get _detailsColumns => TorrentDetailsColumns.build(
    l: l,
    entries: _entriesByPath,
    visible: _torrentColumns,
    formatSize: _size,
    onSort: _setDetailSort,
    sortField: _detailSort?.field,
    sortAscending: _detailSort?.ascending ?? true,
  );

  void _setTorrentColumns(Set<String> columns) {
    setState(() => _torrentColumns = Set.of(columns));
    unawaited(
      _preferences?.setStringList('torrent.detailColumns', columns.toList()),
    );
  }

  void _toggleTorrentColumn(String id) {
    final columns = Set<String>.of(_torrentColumns);
    if (!columns.remove(id)) columns.add(id);
    _setTorrentColumns(columns);
  }

  void _togglePreview() {
    setState(() => _previewVisible = !_previewVisible);
    unawaited(_preferences?.setBool('torrent.preview', _previewVisible));
  }

  Widget _fileBrowser(
    BuildContext context,
    FolderListState state,
    SelectionState selection,
    TabbedFolderKeyboardController keyboard,
  ) => FileListViewBuilder.build(
    state: state,
    selectionState: selection,
    isDesktopPlatform: _desktop,
    onNavigateToPath: (path) =>
        TabNavigator.updateTabPath(context, widget.tabId, path),
    onFileTap: (file, _) => unawaited(_activateFile(file)),
    toggleFileSelection: _selectFile,
    toggleFolderSelection: _selectFile,
    clearSelection: _clearSelection,
    dragSelectionController: _drag,
    showFileTags: _showFileTags,
    showDeleteTagDialog: tag_dialogs.showDeleteTagDialog,
    showAddTagToFileDialog: tag_dialogs.showAddTagToFileDialog,
    toggleSelectionMode: () => _selection.add(const ToggleSelectionMode()),
    columnVisibility: _columns,
    onColumnVisibilityChanged: _setColumns,
    onSortOptionSelected: _setSort,
    showContextMenu: _backgroundMenu,
    isPreviewPaneVisible: _previewVisible,
    previewPaneWidthListenable: _previewWidth,
    onZoomLevelChanged: _setZoom,
    onPreviewPaneWidthChanged: (width) => _previewWidth.value = width,
    onPreviewPaneWidthCommitted: (width) => _previewWidth.value = width,
    onPreviewPaneToggled: _togglePreview,
    scrollController: _scroll,
    itemKeyForPath: keyboard.itemKeyForPath,
    immediateSelectionForPath: keyboard.immediateSelectionForPath,
    onGridCrossAxisCountChanged: (count) => _crossAxisCount = count,
    tabId: widget.tabId,
  );

  void _backgroundMenu(BuildContext context, Offset position) {
    final paths = _selection.state.allSelectedPaths;
    if (paths.isEmpty) return;
    if (paths.length == 1) {
      showFileContextMenu(
        context: context,
        file: File(paths.single),
        fileTags: const [],
        isVideo: false,
        isImage: false,
        globalPosition: position,
      );
    } else {
      showMultipleFilesContextMenu(
        context: context,
        selectedPaths: paths,
        globalPosition: position,
        onClearSelection: _clearSelection,
      );
    }
  }

  List<ContextMenuSection> _torrentMenuSections(
    BuildContext context,
    List<String> paths,
  ) {
    final entries = paths.map(_entryForPath).whereType<TorrentEntry>().toList();
    if (entries.isEmpty) return [];
    final entry = entries.first;
    final pending = const [
      'active',
      'waiting',
      'paused',
    ].contains(entry.status);
    ContextMenuAction action(String id, String label, IconData icon) =>
        ContextMenuAction(
          id: 'torrent_$id',
          label: label,
          icon: icon,
          onSelected: (_) => _entryAction(entry, id),
        );
    return [
      ContextMenuSection(
        title: l.torrents,
        actions: [
          if (entries.length == 1) ...[
            if (_desktop && !pending)
              action(
                'download',
                l.torrentDownload,
                PhosphorIconsLight.downloadSimple,
              ),
            if (_desktop && const ['active', 'waiting'].contains(entry.status))
              action('pause', l.torrentPause, PhosphorIconsLight.pause),
            if (_desktop && entry.status == 'paused')
              action('resume', l.torrentResume, PhosphorIconsLight.play),
            if (pending) action('stop', l.torrentStop, PhosphorIconsLight.stop),
            if (entry.downloadDir != null)
              action(
                'folder',
                l.torrentOpenFolder,
                PhosphorIconsLight.folderOpen,
              ),
            action('group', l.torrentGroup, PhosphorIconsLight.tag),
            action(
              'details',
              '${l.torrents} · ${l.properties}',
              PhosphorIconsLight.info,
            ),
          ],
          ContextMenuAction(
            id: 'torrent_copy_magnet',
            label: l.torrentCopyMagnet,
            icon: PhosphorIconsLight.link,
            onSelected: (_) => _run(() async {
              final links = entries
                  .map(
                    (item) => MagnetLink.fromMetadata(
                      hash: item.hash,
                      name: item.name,
                      trackers: item.trackers,
                      sourceUri: item.sourceUri,
                    ).plainUri,
                  )
                  .join('\n');
              await Clipboard.setData(ClipboardData(text: links));
            }),
          ),
          ContextMenuAction(
            id: 'torrent_remove',
            label: l.torrentRemove,
            icon: PhosphorIconsLight.minusCircle,
            isDestructive: true,
            onSelected: (_) =>
                entries.length == 1 ? _remove(entry) : _removeEntries(entries),
          ),
        ],
      ),
    ];
  }

  Future<void> _removeSelected() => _removeEntries(
    _selection.state.allSelectedPaths
        .map(_entryForPath)
        .whereType<TorrentEntry>()
        .toList(),
  );

  Future<void> _deleteSelected({bool permanent = false}) async {
    final paths = _selection.state.allSelectedPaths;
    if (paths.any((path) => path.startsWith('#torrents/'))) {
      await _removeSelected();
      return;
    }
    await FileOperationsHandler.handleDelete(
      context: context,
      folderListBloc: _operations,
      selectedFiles: paths,
      selectedFolders: const [],
      selectionBloc: _selection,
      permanent: permanent,
      onClearSelection: _clearSelection,
    );
  }

  Future<void> _removeEntries(List<TorrentEntry> entries) async {
    if (entries.isEmpty) return;
    if (entries.length == 1) {
      await _remove(entries.single);
      return;
    }
    final confirmed = await CbDialog.show<bool>(
      context: context,
      dialog: CbDialog(
        title: l.torrentRemove,
        subtitle:
            '${l.itemsSelected(entries.length)}\n\n${l.torrentRemoveHint}',
        actions: [
          CbButton(
            label: l.cancel,
            onPressed: () => Navigator.pop(context, false),
          ),
          CbButton(
            label: l.torrentRemove,
            variant: CbButtonVariant.danger,
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _run(() async {
        for (final entry in entries) {
          await _service.remove(entry);
        }
        _clearSelection();
        await _load();
      });
    }
  }

  Future<void> _refreshLibrary() async {
    if (_importing) return;
    setState(() => _importing = true);
    try {
      await _run(() async {
        if (!_ready) await _initialize();
        if (!mounted || !await _storageReady()) return;
        FileIconHelper.invalidateExtension('.torrent');
        await _service.refreshImports();
        await _load();
      });
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Widget _browserNavigationBar() => PathNavigationBar(
    tabId: widget.tabId,
    pathController: _address,
    currentPath: '#torrents',
    tabPath: '#torrents',
    enablePathEditing: false,
    onPathSubmitted: (path) =>
        TabNavigator.updateTabPath(context, widget.tabId, path),
    canNavigateToParent: false,
    onNavigateHome: () =>
        TabNavigator.updateTabPath(context, widget.tabId, '#home'),
    breadcrumbSegments: [
      BreadcrumbSegment(
        label: l.torrents,
        icon: PhosphorIconsLight.downloadSimple,
      ),
    ],
  );

  Widget _browserSearchBar() => tab_components.SearchBar(
    currentPath: '#torrents',
    tabId: widget.tabId,
    initialQuery: _query,
    focusNode: _focus,
    onCloseSearch: _closeSearch,
    showTagSearch: false,
    showGlobalSearchToggle: false,
    showTipsButton: false,
    onQueryChanged: _queryChanged,
    onClearSearch: () {
      _queryChanged('');
    },
    onRegexChanged: (value) {
      _useRegex = value;
      _queryChanged(_query);
    },
    onSearchWithOptions: (query, regex) {
      _query = query;
      _useRegex = regex;
      _resetVisibleLimit();
      unawaited(_load());
    },
  );

  List<Widget> _browserActions(List<Widget> actions, double width) {
    final orderedActions = _desktop
        ? [
            actions.first,
            _filterMenu(),
            actions[1],
            _filesPaneAction(),
            ...actions.skip(2),
          ]
        : actions;
    final materialActions = orderedActions
        .map(
          (action) => Material(type: MaterialType.transparency, child: action),
        )
        .toList();
    if (width >= 760) return materialActions;
    final pinned = _desktop ? 2 : 0;
    final actionWidth = width * (_showSearch ? 0.36 : 0.55);
    final scrollWidth = actionWidth - pinned * CbSizes.controlLg;
    return [
      ...materialActions.take(pinned),
      SizedBox(
        width: _desktop && scrollWidth < CbSizes.controlLg
            ? CbSizes.controlLg
            : scrollWidth,
        child: SingleChildScrollView(
          controller: _browserActionsScroll,
          scrollDirection: Axis.horizontal,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: materialActions.skip(pinned).toList(),
          ),
        ),
      ),
    ];
  }

  Widget _torrentToolbar() => SizedBox(
    height: 48,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: CbSpacing.md),
      child: Row(
        spacing: CbSpacing.md,
        children: [
          if (_ready)
            Text(
              l.torrentLibraryCount(
                _data.libraryTotal,
                matching: _data.total == _data.libraryTotal
                    ? null
                    : _data.total,
              ),
              key: const ValueKey('torrent-library-count'),
              maxLines: 1,
              style: CbTypography.caption.copyWith(
                color: context.cbColors.textPrimary,
              ),
            ),
          Expanded(child: _torrentCommands()),
        ],
      ),
    ),
  );

  Widget _torrentCommands() => Scrollbar(
    controller: _toolbarScroll,
    thumbVisibility: true,
    interactive: true,
    scrollbarOrientation: ScrollbarOrientation.bottom,
    child: SingleChildScrollView(
      key: const ValueKey('torrent-toolbar'),
      controller: _toolbarScroll,
      scrollDirection: Axis.horizontal,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _importMenu(),
          if (!_desktop) ...[
            const SizedBox(width: CbSpacing.sm),
            CbButton(
              key: const ValueKey('torrent-scan-folder-action'),
              label: l.torrentScanFolder,
              icon: PhosphorIconsLight.folder,
              onPressed: !_ready || _service.scan.running ? null : _scanFolder,
            ),
          ] else ...[
            const SizedBox(width: CbSpacing.sm),
            CbButton(
              key: const ValueKey('torrent-add-link-action'),
              label: l.torrentAddLink,
              icon: PhosphorIconsLight.link,
              onPressed: !_ready ? null : _addLink,
            ),
          ],
          const SizedBox(width: CbSpacing.sm),
          CbButton(
            key: const ValueKey('torrent-organize-action'),
            label: l.torrentOrganize,
            icon: PhosphorIconsLight.folders,
            onPressed: !_ready || _service.scan.running || _storageBusy
                ? null
                : () => unawaited(_openOrganizeTool()),
          ),
          if (!_desktop) ...[_filterMenu(), _filesPaneAction()],
          CbButton.icon(
            key: const ValueKey('torrent-settings-action'),
            icon: PhosphorIconsLight.gear,
            tooltip: l.settings,
            onPressed: !_ready ? null : () => unawaited(_openSettings()),
          ),
          if (_ready) ...[const SizedBox(width: CbSpacing.md), _storageBar()],
        ],
      ),
    ),
  );

  Widget _filesPaneAction() => _desktop
      ? IconButton(
          key: const ValueKey('torrent-files-pane-toggle'),
          icon: const Icon(PhosphorIconsLight.listBullets),
          tooltip: l.torrentToggleFiles,
          isSelected: _filesPaneVisible,
          onPressed: !_ready ? null : _toggleFilesPane,
        )
      : CbButton.icon(
          key: const ValueKey('torrent-files-pane-toggle'),
          icon: PhosphorIconsLight.listBullets,
          tooltip: l.torrentToggleFiles,
          variant: _filesPaneVisible
              ? CbButtonVariant.secondary
              : CbButtonVariant.ghost,
          onPressed: !_ready ? null : _toggleFilesPane,
        );

  Widget _importMenu() => Material(
    type: MaterialType.transparency,
    child: MenuAnchor(
      builder: (context, controller, child) => CbButton(
        key: const ValueKey('torrent-import-action'),
        label: l.torrentImportMenu,
        icon: PhosphorIconsLight.plus,
        trailingIcon: PhosphorIconsLight.caretDown,
        variant: CbButtonVariant.primary,
        onPressed: !_ready || _service.scan.running
            ? null
            : () {
                if (controller.isOpen) {
                  controller.close();
                } else {
                  controller.open();
                }
              },
      ),
      menuChildren: [
        MenuItemButton(
          key: const ValueKey('torrent-import-files-action'),
          leadingIcon: const Icon(PhosphorIconsLight.file),
          onPressed: _import,
          child: Text(l.torrentImport),
        ),
        if (_desktop) ...[
          MenuItemButton(
            key: const ValueKey('torrent-scan-folder-action'),
            leadingIcon: const Icon(PhosphorIconsLight.folder),
            onPressed: _scanFolder,
            child: Text(l.torrentScanFolder),
          ),
          MenuItemButton(
            key: const ValueKey('torrent-scan-system-action'),
            leadingIcon: const Icon(PhosphorIconsLight.hardDrives),
            onPressed: _scanSystem,
            child: Text(l.torrentScanSystem),
          ),
          const Divider(height: 1),
          if (Platform.isWindows)
            MenuItemButton(
              key: const ValueKey('torrent-qbittorrent-import-action'),
              leadingIcon: const Icon(PhosphorIconsLight.downloadSimple),
              onPressed: _importQbittorrent,
              child: Text(l.qbittorrentImport),
            ),
          for (final client in TorrentClient.values)
            if (Platform.isWindows ||
                client == TorrentClient.transmission ||
                client == TorrentClient.deluge)
              MenuItemButton(
                key: ValueKey('torrent-import-${client.name}-action'),
                leadingIcon: const Icon(PhosphorIconsLight.downloadSimple),
                onPressed: () => _importClient(client),
                child: Text(l.torrentImportFrom(client.label)),
              ),
        ],
      ],
    ),
  );

  bool get _hasFilters => _status.isNotEmpty || _category.isNotEmpty;

  Widget _filterMenu() => PopupMenuButton<String>(
    popUpAnimationStyle: CbPopoverTransition.menuStyleOf(context),
    key: const ValueKey('torrent-filter-menu'),
    tooltip: l.torrentColumn('filters'),
    style: _desktop && _hasFilters
        ? CbToolbarIconTheme.activeMenuStyle(context)
        : null,
    icon: Icon(
      PhosphorIconsLight.funnel,
      color: !_desktop && _hasFilters
          ? Theme.of(context).colorScheme.primary
          : null,
    ),
    itemBuilder: (_) => [
      PopupMenuItem(enabled: false, child: Text(l.torrentStatusLabel)),
      for (final status in [
        '',
        'library',
        'active',
        'waiting',
        'paused',
        'complete',
        'error',
      ])
        CheckedPopupMenuItem(
          value: 'status:$status',
          checked: _status == status,
          child: Text(status.isEmpty ? l.all : l.torrentStatus(status)),
        ),
      const PopupMenuDivider(),
      PopupMenuItem(enabled: false, child: Text(l.columnType)),
      for (final category in ['', 'video', 'audio', 'documents', 'other'])
        CheckedPopupMenuItem(
          value: 'category:$category',
          checked: _category == category,
          child: Text(category.isEmpty ? l.all : l.torrentCategory(category)),
        ),
    ],
    onSelected: (value) {
      setState(() {
        if (value.startsWith('status:')) _status = value.substring(7);
        if (value.startsWith('category:')) _category = value.substring(9);
      });
      _resetVisibleLimit();
      unawaited(_load());
    },
  );

  @override
  Widget build(BuildContext context) => MultiBlocProvider(
    providers: [
      BlocProvider.value(value: _selection),
      BlocProvider.value(value: _operations),
    ],
    child: BlocBuilder<SelectionBloc, SelectionState>(
      builder: (context, selection) => LayoutBuilder(
        builder: (context, constraints) {
          final state = _folderState();
          final actions = SharedActionBar.buildCommonActions(
            context: context,
            onSearchPressed: () => _showSearch ? _closeSearch() : _openSearch(),
            isSearchActive: _showSearch,
            currentSortOption: _sort,
            onSortOptionSelected: _setSort,
            allowedSortOptions: TorrentRepository.sortOptions,
            sortAction: _sortMenu(),
            viewMode: _viewMode,
            onViewModeToggled: () {},
            onViewModeSelected: _setView,
            allowedViewModes: _viewModes,
            currentGridZoomLevel: _zoom,
            onGridZoomChanged: _setZoom,
            onRefresh: _refreshLibrary,
            refreshTooltip: l.torrentRefreshImport,
            onSelectionModeToggled: () =>
                _selection.add(const ToggleSelectionMode()),
            showDesktopViewModes: _desktop,
            onColumnSettingsPressed: _showColumns,
            onPreviewPaneToggled: _togglePreview,
            isPreviewPaneVisible: _previewVisible,
          );
          return FileDetailsColumns(
            columns: _detailsColumns,
            onToggle: _toggleTorrentColumn,
            hasCustomSort: _detailSort != null,
            allowedBaseSortOptions: TorrentRepository.sortOptions,
            child: FileEntryPresentation(
              virtualPaths: _virtualPaths,
              names: _namesByPath,
              child: FileContextMenuExtension(
                sections: _torrentMenuSections,
                allowPaste: false,
                isVirtual: (path) => path.startsWith('#torrents/'),
                onOpen: (file) => _activateFile(file),
                child: BrowserLikeFileSurface(
                  selectionState: selection,
                  selectionTotalSize: selection.selectedFilePaths.fold<int>(
                    0,
                    (total, path) =>
                        total + (_entriesByPath[path]?.totalBytes ?? 0),
                  ),
                  viewMode: _viewMode,
                  isDesktop: _desktop,
                  visiblePaths: _listedPaths,
                  onClearSelection: _clearSelection,
                  showRemoveTagsDialog: (_) {},
                  showManageAllTagsDialog: (_) {},
                  showDeleteConfirmationDialog: (_) =>
                      unawaited(_deleteSelected()),
                  showAppBar: true,
                  keyboardFolderListState: state,
                  onBackInTabHistory: () => context
                      .read<TabManagerBloc>()
                      .backNavigationToPath(widget.tabId),
                  focusFolderPath: (_) {},
                  focusFilePath: (path) => _selectFile(path),
                  selectRange: _selectRange,
                  activateEntity: (entity) =>
                      unawaited(_activateFile(File(entity.path))),
                  onSelectAll: _selectAll,
                  onCopy: () => _operations.add(
                    CopyFiles(
                      _selection.state.allSelectedPaths
                          .where((path) => !path.startsWith('#torrents/'))
                          .map(File.new)
                          .toList(),
                    ),
                  ),
                  onCut: () => _operations.add(
                    CutFiles(
                      _selection.state.allSelectedPaths
                          .where((path) => !path.startsWith('#torrents/'))
                          .map(File.new)
                          .toList(),
                    ),
                  ),
                  onDelete: (_, permanent) =>
                      _deleteSelected(permanent: permanent),
                  gridCrossAxisCount: _crossAxisCount,
                  pathNavigationBar: _browserNavigationBar(),
                  onRefresh: _refreshLibrary,
                  onSearch: _openSearch,
                  onEscape: () =>
                      _showSearch ? _closeSearch() : _clearSelection(),
                  onViewScaleDelta: _scaleView,
                  showSearchBar: _showSearch,
                  searchBar: _browserSearchBar(),
                  actions: _browserActions(actions, constraints.maxWidth),
                  bodyBuilder: (context, keyboard) {
                    _keyboard = keyboard;
                    return Material(
                      type: MaterialType.transparency,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _torrentToolbar(),
                          if (!_desktop)
                            Padding(
                              padding: const EdgeInsets.all(12),
                              child: Text(l.torrentDesktopOnly),
                            ),
                          if (_error != null ||
                              _ready && _service.lastError != null)
                            Padding(
                              padding: const EdgeInsets.all(12),
                              child: SelectableText(
                                _error ?? _service.lastError!,
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ),
                            ),
                          Expanded(
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                if (!_ready)
                                  const SizedBox.shrink()
                                else if (_data.entries.isEmpty)
                                  Center(
                                    child: Padding(
                                      padding: const EdgeInsets.all(24),
                                      child: Text(l.torrentEmpty),
                                    ),
                                  )
                                else
                                  NotificationListener<Notification>(
                                    key: const ValueKey('torrent-file-browser'),
                                    onNotification: _onBrowserScroll,
                                    child: _fileBrowser(
                                      context,
                                      state,
                                      selection,
                                      keyboard,
                                    ),
                                  ),
                                if (_loading ||
                                    _importing ||
                                    (_ready && _service.scan.running))
                                  const Positioned(
                                    left: 0,
                                    right: 0,
                                    bottom: 0,
                                    child: IgnorePointer(
                                      child: SlimProgressBar(),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (_ready && _filesPaneVisible)
                            TorrentFilesPane(
                              service: _service,
                              entry: _filesPaneEntry(selection),
                              height: _filesPaneHeight.clamp(
                                _minFilesPaneHeight,
                                (MediaQuery.sizeOf(context).height * 0.6).clamp(
                                  _minFilesPaneHeight,
                                  double.infinity,
                                ),
                              ),
                              onResize: (delta) => setState(
                                () => _filesPaneHeight =
                                    (_filesPaneHeight + delta).clamp(
                                      _minFilesPaneHeight,
                                      MediaQuery.sizeOf(context).height * 0.6,
                                    ),
                              ),
                              onResizeEnd: () => unawaited(
                                _preferences?.setDouble(
                                  'torrent.filesPaneHeight',
                                  _filesPaneHeight,
                                ),
                              ),
                              onClose: _toggleFilesPane,
                              formatSize: _size,
                              canFetchMetadata: _desktop,
                            ),
                          if (_desktop && selection.isSelectionMode)
                            const SizedBox(
                              height: SelectionSummaryTooltip.height,
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          );
        },
      ),
    ),
  );

  bool get _canLoadMore =>
      !_loading &&
      !_fetching &&
      _lastLoadError == null &&
      _data.entries.length < _data.total;

  bool _onBrowserScroll(Notification notification) {
    final origin = switch (notification) {
      ScrollUpdateNotification(:final context) => context,
      ScrollMetricsNotification(:final context) => context,
      _ => null,
    };
    if (origin == null) return false;
    final scrollable = Scrollable.maybeOf(origin);
    if (scrollable == null) return false;
    final position = scrollable.position;
    // Tree and columns have their own scrollables. Ignore the preview pane
    // and any other scrollable that does not contain the torrent results.
    if (!_scroll.positions.contains(position) &&
        (position.axis != Axis.vertical ||
            (origin.findAncestorWidgetOfExactType<FileTreeView>() == null &&
                origin.findAncestorWidgetOfExactType<MillerColumnsView>() ==
                    null))) {
      return false;
    }
    _resultsScrollable = scrollable;
    if (notification is ScrollUpdateNotification && _refresh != null) {
      _refresh!.cancel();
      _refresh = null;
      _scheduleRefresh();
    }
    _scheduleLoadMore(scrollable);
    return false;
  }

  void _scheduleLoadMore(ScrollableState scrollable) {
    final position = scrollable.position;
    if (_loadMoreScheduled ||
        !_canLoadMore ||
        !position.hasContentDimensions ||
        position.extentAfter > _loadAheadDistance) {
      return;
    }

    _loadMoreScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadMoreScheduled = false;
      if (!mounted || !scrollable.mounted || !_canLoadMore) return;
      if (scrollable.position.extentAfter > _loadAheadDistance) return;
      _visibleLimit = _data.entries.length + _batchSize;
      unawaited(_load(append: true));
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Widget _scanProgress(TorrentScanProgress scan) {
    final summary = l.torrentScanSummary(
      scan.visited,
      scan.imported,
      scan.duplicates,
      scan.failed,
    );
    return CbTooltip(
      message: scan.running && scan.currentPath.isNotEmpty
          ? '$summary\n${scan.currentPath}'
          : summary,
      child: Text(
        summary,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: CbTypography.caption.copyWith(
          color: context.cbColors.textSecondary,
        ),
      ),
    );
  }

  String _entryStatus(TorrentEntry entry) =>
      '${l.torrentStatus(entry.status)}'
      '${entry.status == 'library' ? '' : ' ${(entry.progress * 100).toStringAsFixed(1)}%'}';

  void _entryAction(TorrentEntry entry, String action) {
    switch (action) {
      case 'download':
        _selectFile(_filePath(entry));
        unawaited(_download(entry));
      case 'pause':
        unawaited(_run(() => _service.pause(entry)));
      case 'resume':
        unawaited(_run(() => _service.resume(entry)));
      case 'stop':
        unawaited(_run(() => _service.stop(entry)));
      case 'folder':
        unawaited(
          _run(() async {
            await OpenFilex.open(entry.downloadDir!);
          }),
        );
      case 'group':
        unawaited(_group(entry));
      case 'details':
        unawaited(_details(entry));
      case 'remove':
        unawaited(_remove(entry));
    }
  }

  static String _size(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KiB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MiB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GiB';
  }
}

/// Supplies existing browser columns from the bounded torrent index page.
/// It is presentation metadata only; filesystem commands keep the real path.
class _TorrentFileStat implements FileStat {
  final TorrentEntry entry;
  const _TorrentFileStat(this.entry);
  @override
  DateTime get changed => entry.addedAt;
  @override
  DateTime get modified => entry.modifiedAt;
  @override
  DateTime get accessed => entry.modifiedAt;
  @override
  FileSystemEntityType get type => FileSystemEntityType.file;
  @override
  int get size => entry.totalBytes;
  @override
  int get mode => 0;
  @override
  String modeString() => '---------';
}

/// Torrent preferences, edited as a draft: nothing is written until Save.
class _TorrentSettingsDialog extends StatefulWidget {
  final TorrentService service;
  const _TorrentSettingsDialog({required this.service});
  @override
  State<_TorrentSettingsDialog> createState() => _TorrentSettingsDialogState();
}

class _TorrentSettingsDialogState extends State<_TorrentSettingsDialog> {
  TorrentService get service => widget.service;
  AppLocalizations get l => AppLocalizations.of(context)!;
  late bool _receiveInBackground = service.receiveInBackground;
  late bool _watchClipboard = service.watchClipboard;
  late bool _showDownloadDialog = service.showDownloadDialog;
  late bool _fetchMagnetMetadata = service.fetchMagnetMetadata;
  late bool _startImmediately = service.startDownloadsImmediately;
  late bool _autoImport = service.autoImport;
  late List<String> _scanRoots = [...service.scanRoots];
  late String? _executable = service.executable;
  late final _downloadDirectory = TextEditingController(
    text: service.defaultDownloadDirectory ?? '',
  );
  String? _error;
  bool _saving = false;

  bool get _desktop =>
      Platform.isWindows || Platform.isMacOS || Platform.isLinux;

  @override
  void dispose() {
    _downloadDirectory.dispose();
    super.dispose();
  }

  Future<void> _chooseDownloadDirectory() async {
    final value = _downloadDirectory.text.trim();
    final exists = p.isAbsolute(value) && await Directory(value).exists();
    if (!mounted) return;
    final directory = await pickDirectoryPath(
      dialogTitle: l.torrentColumn('destination'),
      initialDirectory: exists ? value : null,
      windowsOptions: const WindowsOptions(lockParentWindow: true),
    );
    if (directory == null || !mounted) return;
    setState(() => _downloadDirectory.text = directory);
  }

  Future<void> _addScanRoot() async {
    final path = await pickDirectoryPath(dialogTitle: l.torrentSources);
    if (path == null || !mounted || _scanRoots.contains(path)) return;
    setState(() => _scanRoots = [..._scanRoots, path]);
  }

  Future<void> _chooseExecutable() async {
    final file = await FilePicker.pickFile();
    final path = file?.path;
    if (path != null && mounted) setState(() => _executable = path);
  }

  Future<void> _save() async {
    if (_saving) return;
    final directory = _downloadDirectory.text.trim();
    if (directory.isNotEmpty && !p.isAbsolute(directory)) {
      setState(() => _error = l.torrentDestinationRequired);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      // The engine path can be refused while aria2 runs; apply it first so a
      // refusal leaves the other preferences untouched.
      final executable = _executable;
      if (executable != null && executable != service.executable) {
        await service.setExecutable(executable);
      }
      if (_receiveInBackground != service.receiveInBackground) {
        await service.setReceiveInBackground(_receiveInBackground);
      }
      if (_showDownloadDialog != service.showDownloadDialog) {
        await service.setShowDownloadDialog(_showDownloadDialog);
      }
      if (directory != (service.defaultDownloadDirectory ?? '')) {
        await service.setDefaultDownloadDirectory(directory);
      }
      if (_fetchMagnetMetadata != service.fetchMagnetMetadata) {
        await service.setFetchMagnetMetadata(_fetchMagnetMetadata);
      }
      if (_startImmediately != service.startDownloadsImmediately) {
        await service.setStartDownloadsImmediately(_startImmediately);
      }
      if (!listEquals(_scanRoots, service.scanRoots)) {
        await service.setScanRoots(_scanRoots);
      }
      // After the sources, so enabling it scans the folders just saved.
      if (_autoImport != service.autoImport) {
        await service.setAutoImport(_autoImport);
      }
      if (_watchClipboard != service.watchClipboard) {
        await service.setWatchClipboard(_watchClipboard);
        if (locator.isRegistered<DesktopWindowingService>()) {
          await locator<DesktopWindowingService>().refreshTorrentClipboard();
        }
      }
      if (mounted) Navigator.of(context).pop();
    } on TorrentSettingsWriteFailed {
      if (mounted) setState(() => _error = l.operationFailed);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _section(String title, List<Widget> children) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: CbSpacing.sm,
    children: [
      Text(title, style: CbTypography.headingSm),
      ...children,
    ],
  );

  Widget _check({
    required String key,
    required String title,
    String? subtitle,
    required bool value,
    required ValueChanged<bool>? onChanged,
  }) => CheckboxListTile(
    key: ValueKey(key),
    contentPadding: EdgeInsets.zero,
    dense: true,
    controlAffinity: ListTileControlAffinity.leading,
    title: Text(title),
    subtitle: subtitle == null ? null : Text(subtitle),
    value: value,
    onChanged: _saving || onChanged == null
        ? null
        : (value) => setState(() => onChanged(value!)),
  );

  @override
  Widget build(BuildContext context) {
    final c = context.cbColors;
    final secondary = CbTypography.body.copyWith(color: c.textSecondary);
    return CbDialog(
      title: '${l.settings} · ${l.torrents}',
      width: 680,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: CbSpacing.xl,
        children: [
          if (_desktop)
            _section(l.torrentOpeningOptions, [
              _check(
                key: 'torrent-watch-clipboard',
                title: l.torrentWatchClipboard,
                subtitle: l.torrentWatchClipboardHint,
                value: _watchClipboard,
                onChanged: (value) => _watchClipboard = value,
              ),
              if (Platform.isWindows)
                _check(
                  key: 'torrent-receive-in-background',
                  title: l.torrentReceiveInBackground,
                  subtitle: l.torrentReceiveInBackgroundHint,
                  value: _receiveInBackground,
                  onChanged: (value) => _receiveInBackground = value,
                ),
              _check(
                key: 'torrent-show-download-dialog',
                title: l.torrentShowDownloadDialog,
                subtitle: l.torrentShowDownloadDialogHint,
                value: !_receiveInBackground && _showDownloadDialog,
                onChanged: _receiveInBackground
                    ? null
                    : (value) => _showDownloadDialog = value,
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: CbSpacing.sm,
                children: [
                  Expanded(
                    child: CbTextField(
                      key: const ValueKey('torrent-default-download-directory'),
                      label: l.torrentColumn('destination'),
                      controller: _downloadDirectory,
                      // Empty means the fallback; show which folder that is.
                      placeholder:
                          service.backgroundDownloadDirectory ?? l.selectFolder,
                      enabled: !_saving,
                      onSubmitted: (_) => _save(),
                    ),
                  ),
                  CbButton(
                    key: const ValueKey('torrent-default-download-browse'),
                    label: l.browse,
                    icon: PhosphorIconsLight.folderOpen,
                    onPressed: _saving ? null : _chooseDownloadDirectory,
                  ),
                ],
              ),
              _check(
                key: 'torrent-fetch-magnet-metadata',
                title: l.torrentFetchMagnetMetadata,
                subtitle: l.torrentFetchMagnetMetadataHint,
                value: _fetchMagnetMetadata,
                onChanged: (value) => _fetchMagnetMetadata = value,
              ),
              _check(
                key: 'torrent-default-start-immediately',
                title: l.torrentStartImmediately,
                value: _startImmediately,
                onChanged: (value) => _startImmediately = value,
              ),
            ]),
          _section(l.torrentSources, [
            _check(
              key: 'torrent-auto-import',
              title: l.torrentAutoImport,
              value: _autoImport,
              onChanged: (value) => _autoImport = value,
            ),
            for (final source in _scanRoots)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      source,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: CbSpacing.md),
                  CbButton.icon(
                    icon: PhosphorIconsLight.x,
                    tooltip: l.delete,
                    size: CbButtonSize.sm,
                    onPressed: _saving
                        ? null
                        : () => setState(
                            () => _scanRoots = _scanRoots
                                .where((s) => s != source)
                                .toList(),
                          ),
                  ),
                ],
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: CbButton(
                label: l.torrentScanFolder,
                icon: PhosphorIconsLight.plus,
                onPressed: _saving ? null : _addScanRoot,
              ),
            ),
          ]),
          Wrap(
            spacing: CbSpacing.md,
            runSpacing: CbSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              CbButton(
                label: l.torrentEngine,
                onPressed: _saving ? null : _chooseExecutable,
              ),
              if (_executable != null)
                SelectableText(_executable!, style: secondary),
            ],
          ),
          if (Platform.isWindows)
            Wrap(
              spacing: CbSpacing.md,
              runSpacing: CbSpacing.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                CbButton(
                  label: l.torrentDefaultApps,
                  icon: PhosphorIconsLight.arrowSquareOut,
                  onPressed: () async {
                    if (!await WindowsAppIcon.openTorrentDefaultSettings() &&
                        mounted) {
                      setState(() => _error = l.operationFailed);
                    }
                  },
                ),
                Text(l.torrentDefaultAppsHint, style: secondary),
              ],
            ),
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
      actions: [
        CbButton(
          key: const ValueKey('torrent-settings-cancel'),
          label: l.cancel,
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
        ),
        CbButton(
          key: const ValueKey('torrent-settings-save'),
          label: l.save,
          variant: CbButtonVariant.primary,
          loading: _saving,
          onPressed: _saving ? null : _save,
        ),
      ],
    );
  }
}

/// The Organize tool: where the library keeps .torrent files. A form only;
/// it returns the choice and the screen applies it.
class _TorrentOrganizeDialog extends StatefulWidget {
  final String mode;
  final String? folder;
  const _TorrentOrganizeDialog({required this.mode, required this.folder});
  @override
  State<_TorrentOrganizeDialog> createState() => _TorrentOrganizeDialogState();
}

class _TorrentOrganizeDialogState extends State<_TorrentOrganizeDialog> {
  late String _mode = widget.mode;
  late String? _folder = widget.folder;
  AppLocalizations get l => AppLocalizations.of(context)!;

  Future<void> _chooseFolder() async {
    final folder = await pickDirectoryPath(dialogTitle: l.torrentStorage);
    if (folder != null && mounted) setState(() => _folder = folder);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.cbColors;
    final inPlace = _mode == 'index';
    final ready = inPlace || _folder != null;
    return CbDialog(
      key: const ValueKey('torrent-organize-dialog'),
      title: l.torrentOrganize,
      subtitle: l.torrentStorageHint,
      width: 560,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: CbSpacing.lg,
        children: [
          CbSelect<String>(
            key: const ValueKey('torrent-storage-mode'),
            value: _mode,
            expand: true,
            items: [
              for (final mode in ['index', 'copy', 'move'])
                CbSelectItem(value: mode, label: l.torrentStorageMode(mode)),
            ],
            onChanged: (value) => setState(() => _mode = value),
          ),
          if (!inPlace)
            Row(
              spacing: CbSpacing.md,
              children: [
                Icon(
                  PhosphorIconsLight.folderSimple,
                  size: CbSizes.iconMd,
                  color: c.textSecondary,
                ),
                Expanded(
                  child: Text(
                    _folder ?? l.torrentNoStorage,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: CbTypography.body.copyWith(
                      color: _folder == null ? c.status.warning : c.textPrimary,
                    ),
                  ),
                ),
                CbButton(
                  key: const ValueKey('torrent-storage-change'),
                  label: l.torrentChangeFolder,
                  icon: PhosphorIconsLight.folderOpen,
                  onPressed: _chooseFolder,
                ),
              ],
            ),
        ],
      ),
      actions: [
        CbButton(
          key: const ValueKey('torrent-organize-cancel'),
          label: l.cancel,
          onPressed: () => Navigator.of(context).pop(),
        ),
        CbButton(
          key: const ValueKey('torrent-organize-apply'),
          label: inPlace ? l.save : l.torrentOrganizeRun,
          variant: CbButtonVariant.primary,
          onPressed: !ready
              ? null
              : () => Navigator.of(context).pop((mode: _mode, folder: _folder)),
        ),
      ],
    );
  }
}
