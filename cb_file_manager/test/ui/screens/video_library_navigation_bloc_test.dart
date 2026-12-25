import 'dart:async';

import 'package:cb_file_manager/services/video_library_cache_service.dart';
import 'package:cb_file_manager/services/video_library_service.dart';
import 'package:cb_file_manager/ui/screens/folder_list/bloc/file_navigation_event.dart';
import 'package:cb_file_manager/ui/screens/folder_list/folder_list_state.dart';
import 'package:cb_file_manager/ui/screens/video_library/video_library_navigation_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class _Library extends Fake implements VideoLibraryService {
  final paths = StreamController<String>();
  @override
  Stream<String> streamLibraryFiles(int libraryId) => paths.stream;

  @override
  Future<void> updateCachedLibraryVideoCount(int libraryId, int count) async {}
}

class _Cache extends Fake implements VideoLibraryCacheService {
  Stream<String> paths = const Stream.empty();
  List<String>? saved;

  @override
  Stream<String> loadCachedFiles(int libraryId) => paths;

  @override
  Future<void> saveFiles(int libraryId, List<String> filePaths) async {
    saved = filePaths;
  }

  @override
  Future<void> invalidateLibrary(int libraryId) async {}
}

void main() {
  test(
    'slow scan shows partial files and finishes with the latest sort',
    () async {
      final library = _Library();
      final cache = _Cache();
      final bloc = VideoLibraryNavigationBloc(
        libraryId: 701,
        libraryService: library,
        cacheService: cache,
      );
      addTearDown(bloc.close);
      final first = bloc.stream.firstWhere((state) => state.files.isNotEmpty);
      bloc.loadLibrary();
      // Synthetic paths keep the test independent of the thumbnail backend.
      library.paths.add('z.test');
      final preview = await first;
      expect(preview.isLoading, isTrue);
      expect(cache.saved, isNull);
      final changed = bloc.stream.firstWhere(
        (s) => s.sortOption == SortOption.nameAsc,
      );
      bloc.add(const FileNavigationSetSortOption(SortOption.nameAsc));
      expect((await changed).isLoading, isTrue);
      final done = bloc.stream.firstWhere((state) => !state.isLoading);
      library.paths.add('a.test');
      await library.paths.close();
      expect((await done).files.map((f) => f.path), ['a.test', 'z.test']);
      expect(preview.files, hasLength(1));
      expect(cache.saved, ['a.test', 'z.test']);
    },
  );

  test('refresh supersedes an unfinished cache read', () async {
    final cached = StreamController<String>();
    final library = _Library();
    final cache = _Cache()..paths = cached.stream;
    final bloc = VideoLibraryNavigationBloc(
      libraryId: 702,
      libraryService: library,
      cacheService: cache,
    );
    addTearDown(bloc.close);
    final first = bloc.stream.firstWhere((s) => s.files.isNotEmpty);
    bloc.loadLibrary();
    for (var i = 0; i < 48; i++) {
      cached.add('cached-$i.test');
    }
    expect((await first).files, hasLength(48));
    final done = bloc.stream.firstWhere((s) => !s.isLoading);
    bloc.refreshLibrary();
    library.paths.add('fresh.test');
    await library.paths.close();
    await done;
    cached.add('late.test');
    await cached.close();
    await bloc.close();
    expect(bloc.state.files.single.path, 'fresh.test');
    expect(cache.saved, ['fresh.test']);
  });

  test('closing the tab cancels the in-progress scan', () async {
    final library = _Library();
    final started = Completer<void>();
    library.paths.onListen = started.complete;
    final bloc = VideoLibraryNavigationBloc(
      libraryId: 703,
      libraryService: library,
      cacheService: _Cache(),
    );
    bloc.loadLibrary();
    await started.future;
    await bloc.close();
    expect(library.paths.hasListener, isFalse);
    await library.paths.close();
  });

  test('saved sort applied before the first load keeps it loading', () async {
    final bloc = VideoLibraryNavigationBloc(libraryId: 1);
    addTearDown(bloc.close);

    bloc.add(
      const FileNavigationSetSortOption(SortOption.sizeDesc, persist: false),
    );
    final state = await bloc.stream.first;

    expect(state.sortOption, SortOption.sizeDesc);
    // Not "loaded with no videos": the library load has not run yet.
    expect(state.isLoading, isTrue);
    expect(state.files, isEmpty);
  });
}
