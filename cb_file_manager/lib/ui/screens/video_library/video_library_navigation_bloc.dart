import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show compute, listEquals;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:cb_file_manager/helpers/core/filesystem_sorter.dart';
import 'package:cb_file_manager/helpers/core/text_utils.dart';
import 'package:cb_file_manager/helpers/media/video_thumbnail_helper.dart';
import 'package:cb_file_manager/services/video_library_service.dart';
import 'package:cb_file_manager/services/video_library_cache_service.dart';
import 'package:cb_file_manager/utils/app_logger.dart';
import 'package:cb_file_manager/ui/utils/file_type_utils.dart';
import 'package:cb_file_manager/ui/utils/scroll_velocity_notifier.dart';

import 'package:cb_file_manager/ui/screens/folder_list/bloc/file_navigation_event.dart';
import 'package:cb_file_manager/ui/screens/folder_list/bloc/file_navigation_state.dart';
import 'package:cb_file_manager/ui/screens/folder_list/folder_list_state.dart';

/// A specialized FileNavigationBloc for video libraries.
/// Uses VideoLibraryService instead of Directory.list() to load files,
/// while keeping the same state shape and API as the parent bloc.
///
/// Usage:
/// ```dart
/// final bloc = VideoLibraryNavigationBloc(libraryId: 42);
/// bloc.loadLibrary(); // triggers loading
/// ```
class VideoLibraryNavigationBloc
    extends Bloc<FileNavigationEvent, FileNavigationState> {
  final VideoLibraryService _libraryService;
  final VideoLibraryCacheService _cacheService;
  final int libraryId;
  int _request = 0;
  bool _scanning = false;
  void Function()? _releaseThumbnailLimit;

  /// The last complete listing and its order in this window.
  static final _memoryCache = <int, ({List<File> files, SortOption sort})>{};

  VideoLibraryNavigationBloc({
    required this.libraryId,
    FileNavigationState? initialState,
    VideoLibraryService? libraryService,
    VideoLibraryCacheService? cacheService,
  }) : _libraryService = libraryService ?? VideoLibraryService(),
       _cacheService = cacheService ?? VideoLibraryCacheService.instance,
       super(
         initialState ??
             FileNavigationState.initial('#video-library/$libraryId'),
       ) {
    on<FileNavigationLoad>(_onLoad);
    on<FileNavigationRefresh>(_onRefresh);
    on<FileNavigationSetViewMode>(_onSetViewMode);
    on<FileNavigationSetGridZoom>(_onSetGridZoom);
    on<FileNavigationSetSortOption>(_onSetSortOption);
    on<FileNavigationFilter>(_onFilter);
    on<FileNavigationSearchByFileName>(_onSearchByFileName);
    on<FileNavigationClearSearchAndFilters>(_onClearSearchAndFilters);
  }

  /// Trigger loading of the library's files.
  void loadLibrary() {
    add(FileNavigationLoad('#video-library/$libraryId', isVirtualPath: true));
  }

  /// Refresh the library's files — forces disk re-scan and clears disk cache.
  void refreshLibrary() {
    add(
      FileNavigationRefresh('#video-library/$libraryId', isVirtualPath: true),
    );
  }

  /// Invalidate both memory and disk cache for a specific library.
  static Future<void> invalidateCache(int libraryId) async {
    _memoryCache.remove(libraryId);
    await VideoLibraryCacheService.instance.invalidateLibrary(libraryId);
  }

  @override
  Future<void> close() {
    _releaseThumbnailLimit?.call();
    return super.close();
  }

  // ── Event handlers ──────────────────────────────────────────────

  Future<void> _onLoad(
    FileNavigationLoad event,
    Emitter<FileNavigationState> emit,
  ) => _loadFiles(event.path, emit);

  Future<void> _onRefresh(
    FileNavigationRefresh event,
    Emitter<FileNavigationState> emit,
  ) => _loadFiles(
    event.path,
    emit,
    refresh: true,
    regenerate: event.forceRegenerateThumbnails,
  );

  Future<void> _loadFiles(
    String path,
    Emitter<FileNavigationState> emit, {
    bool refresh = false,
    bool regenerate = false,
  }) async {
    final request = ++_request;
    bool active() => request == _request && !isClosed && !emit.isDone;
    _releaseThumbnailLimit?.call();
    _releaseThumbnailLimit = null;
    void Function()? releaseThumbnailLimit;
    final cached = refresh ? null : _memoryCache[libraryId];
    final warmFiles =
        cached != null &&
            cached.files.isNotEmpty &&
            cached.sort == state.sortOption
        ? cached.files
        : null;
    _scanning = true;
    emit(
      state.copyWith(
        isLoading: warmFiles == null,
        currentPath: Directory(path),
        files: warmFiles,
        error: null,
      ),
    );

    final files = <File>[];
    Timer? previewTimer;
    // Keep the previous grid intact during refresh. On first open append in
    // discovery order, so scrolling doesn't jump with every new batch.
    final showPreview = state.files.isEmpty;
    var displayed = 0;
    void preview() {
      previewTimer?.cancel();
      previewTimer = null;
      if (!active() || !showPreview || displayed == files.length) return;
      displayed = files.length;
      emit(state.copyWith(files: List<File>.of(files), folders: const []));
    }

    Future<void> read(Stream<String> paths, {bool fromCache = false}) async {
      var received = 0;
      await emit.onEach<String>(
        paths.takeWhile((_) => active()).asyncMap<String>((entry) {
          // A ready stream can deliver all paths as microtasks. Yield to
          // input and frame events between small groups of entries.
          if (++received % 64 == 0) {
            return Future<String>.delayed(Duration.zero, () => entry);
          }
          return entry;
        }),
        onData: (entry) {
          if (!active()) return;
          files.add(File(entry));
          if (!showPreview) return;
          if (displayed == 0 && files.length == 48) {
            preview();
          } else if (!fromCache ||
              displayed == 0 ||
              files.length - displayed >= 256) {
            // Beyond the first screen, publish cache validation in larger
            // chunks than a live scan to avoid repeatedly rebuilding the grid.
            previewTimer ??= Timer(
              Duration(milliseconds: displayed == 0 ? 50 : 200),
              preview,
            );
          }
        },
      );
    }

    try {
      if (refresh) {
        _memoryCache.remove(libraryId);
        await _cacheService.invalidateLibrary(libraryId);
        if (!active()) return;
      }
      if (cached != null && cached.files.isNotEmpty) {
        files.addAll(cached.files);
      } else if (!refresh) {
        await read(_cacheService.loadCachedFiles(libraryId), fromCache: true);
        if (!active()) return;
      }
      final scan = files.isEmpty;
      if (scan) {
        releaseThumbnailLimit =
            VideoThumbnailHelper.limitConcurrencyDuringLibraryScan();
        _releaseThumbnailLimit = releaseThumbnailLimit;
        await read(_libraryService.streamLibraryFiles(libraryId));
        if (!active()) return;
      }

      // Sorting by date, size or media properties can be slower than scanning.
      // Show the first results while it runs, and sort the full list only once
      // unless the user changes the order during the sort.
      previewTimer?.cancel();
      if (scan ||
          (displayed == 0 &&
              cached == null &&
              (files.length > 48 ||
                  FileSystemSorter.needsStats(state.sortOption)))) {
        preview();
      }
      late List<File> sorted;
      SortOption option;
      do {
        option = state.sortOption;
        if (cached != null &&
            cached.files.isNotEmpty &&
            cached.sort == option &&
            !FileSystemSorter.needsStats(option)) {
          sorted = cached.files;
        } else if (scan &&
            files.length >= 512 &&
            option.metadataColumn == null) {
          // Includes wire decoding and the Dart fallback for standard sorts.
          sorted = await compute(_sortScannedFiles, (
            paths: [for (final file in files) file.path],
            sort: option,
          ));
        } else {
          sorted = await FileSystemSorter.sortFiles(files, option);
        }
        if (!active()) return;
        // The full discovery order is already usable. Apply the final order
        // once scrolling stops so tiles do not shift under the pointer.
        while (scan &&
            displayed > 0 &&
            ScrollVelocityNotifier.instance.isScrolling) {
          await Future<void>.delayed(const Duration(milliseconds: 80));
          if (!active()) return;
        }
      } while (option != state.sortOption);

      // Metadata sorts can change on disk. Recheck them after showing the
      // warm list, and keep that list when its order is still current.
      if (warmFiles != null && listEquals(warmFiles, sorted)) {
        sorted = warmFiles;
      }
      releaseThumbnailLimit?.call();
      _scanning = false;
      if (sorted.isNotEmpty) {
        _memoryCache[libraryId] = (files: sorted, sort: option);
      }
      emit(state.copyWith(isLoading: false, files: sorted, folders: const []));
      if (regenerate) {
        VideoThumbnailHelper.regenerateThumbnailsForDirectory(path);
      } else {
        _prefetchThumbnails(sorted, path);
      }
      if (scan) {
        await _cacheService.saveFiles(
          libraryId,
          sorted.map((f) => f.path).toList(),
        );
        if (active()) {
          await _libraryService.updateCachedLibraryVideoCount(
            libraryId,
            sorted.length,
          );
        }
      }
    } catch (e) {
      if (!active()) return;
      AppLogger.error('Video library load failed', error: e);
      emit(state.copyWith(isLoading: false, error: e.toString()));
    } finally {
      previewTimer?.cancel();
      releaseThumbnailLimit?.call();
      if (identical(_releaseThumbnailLimit, releaseThumbnailLimit)) {
        _releaseThumbnailLimit = null;
      }
      if (request == _request) _scanning = false;
    }
  }

  void _onSetViewMode(
    FileNavigationSetViewMode event,
    Emitter<FileNavigationState> emit,
  ) {
    emit(state.copyWith(viewMode: event.viewMode));
  }

  void _onSetGridZoom(
    FileNavigationSetGridZoom event,
    Emitter<FileNavigationState> emit,
  ) {
    emit(state.copyWith(gridZoomLevel: event.zoomLevel));
  }

  Future<void> _onSetSortOption(
    FileNavigationSetSortOption event,
    Emitter<FileNavigationState> emit,
  ) async {
    // The saved sort arrives before the first load. Clearing isLoading on the
    // still-empty list showed "no videos" until the library load emitted.
    if (_scanning || state.files.isEmpty) {
      emit(state.copyWith(sortOption: event.sortOption));
      return;
    }
    final request = ++_request;
    final files = state.files;
    emit(state.copyWith(isLoading: true, sortOption: event.sortOption));

    final sortedFiles = await FileSystemSorter.sortFiles(
      files.cast<File>(),
      event.sortOption,
    );

    if (request != _request || isClosed || emit.isDone) return;
    if (identical(_memoryCache[libraryId]?.files, files)) {
      _memoryCache[libraryId] = (files: sortedFiles, sort: event.sortOption);
    }
    emit(
      state.copyWith(
        isLoading: false,
        files: sortedFiles,
        sortOption: event.sortOption,
      ),
    );
  }

  void _onFilter(
    FileNavigationFilter event,
    Emitter<FileNavigationState> emit,
  ) {
    // For video libraries, we don't support filtering by type since
    // all files are already videos. Just emit current state.
    emit(state.copyWith(currentFilter: event.fileType));
  }

  void _onSearchByFileName(
    FileNavigationSearchByFileName event,
    Emitter<FileNavigationState> emit,
  ) {
    final query = event.query;
    final results = state.files
        .where((f) => TextUtils.matchesSearch(f.path, query))
        .toList();
    emit(
      state.copyWith(
        searchResults: results,
        currentSearchQuery: event.query,
        isSearchByName: true,
        searchRecursive: event.recursive,
      ),
    );
  }

  void _onClearSearchAndFilters(
    FileNavigationClearSearchAndFilters event,
    Emitter<FileNavigationState> emit,
  ) {
    emit(
      state.copyWith(
        searchResults: const [],
        currentSearchQuery: null,
        currentFilter: null,
        isSearchByName: false,
      ),
    );
  }

  void _prefetchThumbnails(List<FileSystemEntity> files, String dirPath) {
    final videoPaths = files
        .whereType<File>()
        .where((f) => FileTypeUtils.isVideoFile(f.path))
        .map((f) => f.path)
        .toList();
    if (videoPaths.isEmpty) return;
    VideoThumbnailHelper.updateDisplayIndexMap(videoPaths);
    VideoThumbnailHelper.setCurrentDirectory(dirPath);
    // The helper eventually queues every path passed to it. Leave the rest
    // to the lazily built tiles as they enter the viewport.
    VideoThumbnailHelper.optimizedBatchPreload(
      videoPaths.take(30).toList(),
      maxConcurrent: 2,
      visibleCount: 10,
    );
  }
}

Future<List<File>> _sortScannedFiles(
  ({List<String> paths, SortOption sort}) input,
) => FileSystemSorter.sortFiles([
  for (final path in input.paths) File(path),
], input.sort);
