import 'package:cb_file_manager/helpers/core/batch_file_probe.dart';
import 'package:path/path.dart' as path;
import 'package:cb_file_manager/helpers/core/search_request_guard.dart';
import 'package:cb_file_manager/helpers/core/search_query.dart';
import 'package:cb_file_manager/helpers/core/text_utils.dart';
import 'dart:async';
import 'package:cb_file_manager/config/languages/current_localizations.dart';
import 'dart:io';
import 'dart:math' as math;
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:cb_file_manager/helpers/tags/tag_manager.dart';
import 'package:cb_file_manager/ui/screens/folder_list/bloc/file_navigation_bloc.dart';
import 'package:cb_file_manager/utils/app_logger.dart';

import 'tag_search_event.dart';

/// State for tag operations and tag-based search.
class TagSearchState extends Equatable {
  final Map<String, List<String>> fileTags;
  final Set<String> allUniqueTags;
  final List<String> searchResultPaths;
  final String? currentSearchTag;
  final bool isGlobalSearch;
  final int? searchResultsTotal;
  final bool isLoading;
  final String? error;

  const TagSearchState({
    this.fileTags = const {},
    this.allUniqueTags = const {},
    this.searchResultPaths = const [],
    this.currentSearchTag,
    this.isGlobalSearch = false,
    this.searchResultsTotal,
    this.isLoading = false,
    this.error,
  });

  TagSearchState copyWith({
    Map<String, List<String>>? fileTags,
    Set<String>? allUniqueTags,
    List<String>? searchResultPaths,
    Object? currentSearchTag = _unset,
    bool? isGlobalSearch,
    Object? searchResultsTotal = _unset,
    bool? isLoading,
    Object? error = _unset,
  }) {
    return TagSearchState(
      fileTags: fileTags ?? this.fileTags,
      allUniqueTags: allUniqueTags ?? this.allUniqueTags,
      searchResultPaths: searchResultPaths ?? this.searchResultPaths,
      currentSearchTag: currentSearchTag is String
          ? currentSearchTag
          : (currentSearchTag == _unset ? this.currentSearchTag : null),
      isGlobalSearch: isGlobalSearch ?? this.isGlobalSearch,
      searchResultsTotal: searchResultsTotal is int
          ? searchResultsTotal
          : (searchResultsTotal == _unset ? this.searchResultsTotal : null),
      isLoading: isLoading ?? this.isLoading,
      error: error is String ? error : (error == _unset ? this.error : null),
    );
  }

  static const _unset = Object();

  List<String> getTags(String filePath) => fileTags[filePath] ?? [];

  @override
  List<Object?> get props => [
    fileTags,
    allUniqueTags,
    searchResultPaths,
    currentSearchTag,
    isGlobalSearch,
    searchResultsTotal,
    isLoading,
    error,
  ];
}

class TagSearchBloc extends Bloc<TagSearchEvent, TagSearchState> {
  final _searchRequests = SearchRequestGuard();
  Timer? _editRefreshTimer;
  List<String> _activeTags = const [];
  String? _activeDirectory;

  final FileNavigationBloc navigationBloc;
  late final StreamSubscription<TagChange> _tagChangeSubscription;

  TagSearchBloc({required this.navigationBloc})
    : super(const TagSearchState()) {
    on<TagSearchApplyAssignments>((event, emit) {
      final updated = Map.of(state.fileTags);
      for (final entry in event.assignments.entries) {
        if (entry.value.isEmpty) {
          updated.remove(entry.key);
        } else {
          updated[entry.key] = entry.value;
        }
      }
      emit(state.copyWith(fileTags: updated, error: null));
    });
    on<TagSearchLoadTagsForFile>(_onLoadTagsForFile);
    on<TagSearchRefreshAfterEdit>(_onRefreshAfterEdit);
    on<TagSearchLoadTagsForFiles>(_onLoadTagsForFiles);
    on<TagSearchLoadAllTags>(_onLoadAllTags);
    on<TagSearchAddTagToFile>(_onAddTagToFile);
    on<TagSearchRemoveTagFromFile>(_onRemoveTagFromFile);
    on<TagSearchDeleteTagGlobally>(_onDeleteTagGlobally);
    on<TagSearchBatchAddTag>(_onBatchAddTag);
    on<TagSearchByTag>(_onSearchByTag);
    on<TagSearchByTagGlobally>(_onSearchByTagGlobally);
    on<TagSearchByMultipleTags>(_onSearchByMultipleTags);
    on<TagSearchByMultipleTagsGlobally>(_onSearchByMultipleTagsGlobally);
    on<TagSearchSetResults>(_onSetResults);
    on<TagSearchClearResults>(_onClearResults);
    on<TagSearchRemovePaths>(_onRemovePaths);

    // Subscribe to TagManager changes to keep state in sync
    _tagChangeSubscription = TagManager.changes.listen(_onTagChanged);
  }

  @override
  Future<void> close() async {
    _editRefreshTimer?.cancel();
    _searchRequests.dispose();
    await _tagChangeSubscription.cancel();
    await super.close();
  }

  void _onRemovePaths(
    TagSearchRemovePaths event,
    Emitter<TagSearchState> emit,
  ) {
    if (event.paths.isEmpty) return;
    _searchRequests.invalidate();
    bool removed(String candidate) =>
        SearchQuery.isRemovedPath(candidate, event.paths);
    final remaining = state.searchResultPaths
        .where((path) => !removed(path))
        .toList();
    final removedCount = state.searchResultPaths.length - remaining.length;
    emit(
      state.copyWith(
        isLoading: false,
        searchResultPaths: remaining,
        searchResultsTotal: state.searchResultsTotal == null
            ? null
            : math.max(0, state.searchResultsTotal! - removedCount),
        fileTags: Map<String, List<String>>.from(state.fileTags)
          ..removeWhere((path, _) => removed(path)),
      ),
    );
  }

  void _onTagChanged(TagChange change) {
    final filePath = change.event;
    if (change.assignments != null || filePath.startsWith('preserve_scroll:')) {
      _editRefreshTimer?.cancel();
      _editRefreshTimer = Timer(const Duration(milliseconds: 150), () {
        if (!isClosed && state.currentSearchTag != null) {
          add(const TagSearchRefreshAfterEdit());
        }
      });
    }

    if (change.assignments case final assignments?) {
      add(TagSearchApplyAssignments(assignments));
    } else if (filePath.startsWith('preserve_scroll:')) {
      add(
        TagSearchLoadTagsForFile(filePath.substring('preserve_scroll:'.length)),
      );
    } else if (filePath == "global:tag_deleted") {
      add(TagSearchLoadAllTags(navigationBloc.state.currentPath.path));
    } else {
      add(TagSearchLoadTagsForFile(filePath));
    }
  }

  /// Refresh membership without blanking the list or entering loading state.
  Future<void> _onRefreshAfterEdit(
    TagSearchRefreshAfterEdit event,
    Emitter<TagSearchState> emit,
  ) async {
    if (_activeTags.isEmpty || state.currentSearchTag == null) return;
    if (state.isLoading) {
      _editRefreshTimer?.cancel();
      _editRefreshTimer = Timer(const Duration(milliseconds: 150), () {
        if (!isClosed) add(const TagSearchRefreshAfterEdit());
      });
      return;
    }
    final request = _searchRequests.begin();
    final tags = List<String>.of(_activeTags);
    final directory = _activeDirectory;
    try {
      final results = directory == null
          ? await TagManager.findFilesByTagGlobally(tags.first)
          : await TagManager.findFilesByTag(directory, tags.first);
      final paths = <String>[];
      for (final file in results.whereType<File>()) {
        if (directory != null && !path.isWithin(directory, file.path)) continue;
        if (!await file.exists()) continue;
        final assigned = await TagManager.getTags(file.path);
        if (tags
            .skip(1)
            .every(
              (query) =>
                  assigned.any((tag) => TextUtils.matchesSearch(tag, query)),
            )) {
          paths.add(file.path);
        }
      }
      if (!_searchRequests.isCurrent(request) || emit.isDone) return;
      emit(
        state.copyWith(
          searchResultPaths: paths,
          searchResultsTotal: paths.length,
          isLoading: false,
        ),
      );
    } catch (error) {
      if (!_searchRequests.isCurrent(request) || emit.isDone) return;
      emit(state.copyWith(isLoading: false, error: error.toString()));
    }
  }

  // ─── Load tags ─────────────────────────────────────────────────

  Future<void> _onLoadTagsForFile(
    TagSearchLoadTagsForFile event,
    Emitter<TagSearchState> emit,
  ) async {
    try {
      final tags = await TagManager.getTags(event.filePath);
      final updatedTags = Map<String, List<String>>.from(state.fileTags);
      if (tags.isEmpty) {
        updatedTags.remove(event.filePath);
      } else {
        updatedTags[event.filePath] = tags;
      }
      emit(state.copyWith(fileTags: updatedTags, error: null));
    } catch (e) {
      AppLogger.warning('Error loading tags for file: $e');
    }
  }

  Future<void> _onLoadTagsForFiles(
    TagSearchLoadTagsForFiles event,
    Emitter<TagSearchState> emit,
  ) async {
    if (event.filePaths.isEmpty) return;
    try {
      emit(state.copyWith(isLoading: true));
      final fileTags = await TagManager.getTagsForFiles(event.filePaths);
      emit(state.copyWith(fileTags: fileTags, isLoading: false, error: null));
    } catch (e) {
      emit(
        state.copyWith(
          isLoading: false,
          error: currentL10n.tsErrorLoadingTags(e.toString()),
        ),
      );
    }
  }

  Future<void> _onLoadAllTags(
    TagSearchLoadAllTags event,
    Emitter<TagSearchState> emit,
  ) async {
    try {
      final tags = await TagManager.getAllUniqueTags(event.directory);
      emit(state.copyWith(allUniqueTags: tags, error: null));
    } catch (e) {
      AppLogger.warning('Error loading all tags: $e');
    }
  }

  // ─── Single tag ops ────────────────────────────────────────────

  Future<void> _onAddTagToFile(
    TagSearchAddTagToFile event,
    Emitter<TagSearchState> emit,
  ) async {
    try {
      await TagManager.addTag(event.filePath, event.tag);
      final tags = await TagManager.getTags(event.filePath);
      final updatedTags = Map<String, List<String>>.from(state.fileTags);
      updatedTags[event.filePath] = tags;
      emit(state.copyWith(fileTags: updatedTags, error: null));
    } catch (e) {
      emit(state.copyWith(error: currentL10n.tsErrorAddingTag(e.toString())));
    }
  }

  Future<void> _onRemoveTagFromFile(
    TagSearchRemoveTagFromFile event,
    Emitter<TagSearchState> emit,
  ) async {
    try {
      await TagManager.removeTag(event.filePath, event.tag);
      final updatedTags = Map<String, List<String>>.from(state.fileTags);
      if (updatedTags.containsKey(event.filePath)) {
        updatedTags[event.filePath] = List.from(updatedTags[event.filePath]!)
          ..remove(event.tag);
        if (updatedTags[event.filePath]!.isEmpty) {
          updatedTags.remove(event.filePath);
        }
      }
      emit(state.copyWith(fileTags: updatedTags, error: null));
    } catch (e) {
      emit(state.copyWith(error: currentL10n.tsErrorRemovingTag(e.toString())));
    }
  }

  Future<void> _onDeleteTagGlobally(
    TagSearchDeleteTagGlobally event,
    Emitter<TagSearchState> emit,
  ) async {
    try {
      await TagManager.deleteTagGlobally(event.tag);
      TagManager.clearCache();
      TagManager.instance.notifyTagChanged("global:tag_deleted");
      add(TagSearchLoadAllTags(event.currentDirectory));
    } catch (e) {
      AppLogger.warning('Error deleting tag globally: $e');
    }
  }

  Future<void> _onBatchAddTag(
    TagSearchBatchAddTag event,
    Emitter<TagSearchState> emit,
  ) async {
    try {
      for (final path in event.filePaths) {
        await TagManager.addTag(path, event.tag);
      }
      final updatedTags = Map<String, List<String>>.from(state.fileTags);
      for (final path in event.filePaths) {
        final tags = await TagManager.getTags(path);
        updatedTags[path] = tags;
      }
      emit(state.copyWith(fileTags: updatedTags, error: null));
    } catch (e) {
      emit(state.copyWith(error: currentL10n.tsErrorBatchAdding(e.toString())));
    }
  }

  // ─── Tag search ───────────────────────────────────────────────

  Future<void> _onSearchByTag(
    TagSearchByTag event,
    Emitter<TagSearchState> emit,
  ) async {
    _activeTags = [event.tag];
    _activeDirectory = event.currentDirectory;
    final request = _searchRequests.begin();
    emit(state.copyWith(isLoading: true));
    try {
      TagManager.clearCache();
      final results = await TagManager.findFilesByTag(
        event.currentDirectory,
        event.tag,
      );
      final paths = results.map((e) => e.path).toList();
      if (!_searchRequests.isCurrent(request) || emit.isDone) return;
      emit(
        state.copyWith(
          isLoading: false,
          searchResultPaths: paths,
          currentSearchTag: event.tag,
          isGlobalSearch: false,
          error: null,
        ),
      );
    } catch (e) {
      if (!_searchRequests.isCurrent(request) || emit.isDone) return;
      emit(
        state.copyWith(
          isLoading: false,
          error: currentL10n.tsTagSearchError(e.toString()),
        ),
      );
    }
  }

  Future<void> _onSearchByTagGlobally(
    TagSearchByTagGlobally event,
    Emitter<TagSearchState> emit,
  ) async {
    _activeTags = [event.tag];
    _activeDirectory = null;
    final request = _searchRequests.begin();
    emit(state.copyWith(isLoading: true, searchResultPaths: []));
    try {
      TagManager.clearCache();
      final results = await TagManager.findFilesByTagGlobally(event.tag);
      final validFiles = await existingTaggedFiles(results);
      final validPaths = validFiles.map((f) => f.path).toList();
      if (!_searchRequests.isCurrent(request) || emit.isDone) return;
      emit(
        state.copyWith(
          isLoading: false,
          searchResultPaths: validPaths,
          currentSearchTag: event.tag,
          isGlobalSearch: true,
          searchResultsTotal: validPaths.length,
          error: null,
        ),
      );
    } catch (e) {
      if (!_searchRequests.isCurrent(request) || emit.isDone) return;
      emit(
        state.copyWith(
          isLoading: false,
          error: currentL10n.tsGlobalTagSearchError(e.toString()),
        ),
      );
    }
  }

  Future<void> _onSearchByMultipleTags(
    TagSearchByMultipleTags event,
    Emitter<TagSearchState> emit,
  ) async {
    _activeTags = List.of(event.tags);
    _activeDirectory = event.currentDirectory;
    final request = _searchRequests.begin();
    emit(state.copyWith(isLoading: true));
    try {
      TagManager.clearCache();
      if (event.tags.isEmpty) {
        emit(state.copyWith(isLoading: false));
        return;
      }

      var results = await TagManager.findFilesByTag(
        event.currentDirectory,
        event.tags.first,
      );

      for (int i = 1; i < event.tags.length; i++) {
        final filtered = <FileSystemEntity>[];
        for (final entity in results) {
          if (entity is File) {
            final tags = await TagManager.getTags(entity.path);
            if (tags.any(
              (tag) => TextUtils.matchesSearch(tag, event.tags[i]),
            )) {
              filtered.add(entity);
            }
          }
        }
        results = filtered;
      }

      final paths = results.map((e) => e.path).toList();
      if (!_searchRequests.isCurrent(request) || emit.isDone) return;
      emit(
        state.copyWith(
          isLoading: false,
          searchResultPaths: paths,
          currentSearchTag: event.tags.join(', '),
          isGlobalSearch: false,
          error: null,
        ),
      );
    } catch (e) {
      if (!_searchRequests.isCurrent(request) || emit.isDone) return;
      emit(
        state.copyWith(
          isLoading: false,
          error: currentL10n.tsMultiTagSearchError(e.toString()),
        ),
      );
    }
  }

  Future<void> _onSearchByMultipleTagsGlobally(
    TagSearchByMultipleTagsGlobally event,
    Emitter<TagSearchState> emit,
  ) async {
    _activeTags = List.of(event.tags);
    _activeDirectory = null;
    final request = _searchRequests.begin();
    emit(state.copyWith(isLoading: true, searchResultPaths: []));
    try {
      TagManager.clearCache();
      if (event.tags.isEmpty) {
        emit(state.copyWith(isLoading: false));
        return;
      }

      final results = await TagManager.findFilesByTagGlobally(event.tags.first);
      final valid = await existingTaggedFiles(results);
      if (!_searchRequests.isCurrent(request) || emit.isDone) return;
      final tagsByPath = await TagManager.getTagsForFiles(
        valid.map((f) => f.path).toList(),
      );
      final validPaths = valid
          .where((file) {
            final tags = tagsByPath[file.path] ?? const <String>[];
            return event.tags
                .skip(1)
                .every(
                  (query) =>
                      tags.any((tag) => TextUtils.matchesSearch(tag, query)),
                );
          })
          .map((f) => f.path)
          .toList();

      if (!_searchRequests.isCurrent(request) || emit.isDone) return;
      emit(
        state.copyWith(
          isLoading: false,
          searchResultPaths: validPaths,
          currentSearchTag: event.tags.join(', '),
          isGlobalSearch: true,
          searchResultsTotal: validPaths.length,
          error: null,
        ),
      );
    } catch (e) {
      if (!_searchRequests.isCurrent(request) || emit.isDone) return;
      emit(
        state.copyWith(
          isLoading: false,
          error: currentL10n.tsGlobalMultiTagSearchError(e.toString()),
        ),
      );
    }
  }

  void _onSetResults(TagSearchSetResults event, Emitter<TagSearchState> emit) {
    _activeTags = [event.tagName];
    _activeDirectory = event.isGlobal
        ? null
        : navigationBloc.state.currentPath.path;
    _searchRequests.invalidate();
    emit(
      state.copyWith(
        searchResultPaths: event.resultPaths,
        currentSearchTag: event.tagName,
        isGlobalSearch: event.isGlobal,
        searchResultsTotal: event.total,
        error: null,
      ),
    );
  }

  void _onClearResults(
    TagSearchClearResults event,
    Emitter<TagSearchState> emit,
  ) {
    _activeTags = const [];
    _editRefreshTimer?.cancel();
    _searchRequests.invalidate();
    emit(
      state.copyWith(
        isLoading: false,
        searchResultPaths: const [],
        currentSearchTag: null,
        isGlobalSearch: false,
        searchResultsTotal: null,
        error: null,
      ),
    );
  }
}
