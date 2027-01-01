import 'dart:async';
import 'dart:io';

import 'package:cb_file_manager/services/video_library_cache_service.dart';
import 'package:cb_file_manager/services/video_library_service.dart';
import 'package:cb_file_manager/ui/screens/folder_list/bloc/file_navigation_event.dart';
import 'package:cb_file_manager/ui/screens/folder_list/folder_list_state.dart';
import 'package:cb_file_manager/ui/screens/video_library/video_library_navigation_bloc.dart';
import 'package:cb_file_manager/ui/utils/scroll_velocity_notifier.dart';
import 'package:flutter_test/flutter_test.dart';

class _Library extends Fake implements VideoLibraryService {
  final paths = StreamController<String>();
  Stream<String>? source;
  @override
  Stream<String> streamLibraryFiles(int libraryId) => source ?? paths.stream;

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
    'cold loading handles input before draining a large burst of files',
    () async {
      const total = 6280;
      var delivered = 0;
      final source = Stream.fromIterable(Iterable<int>.generate(total)).map((
        i,
      ) {
        delivered++;
        return '${total - i}.test';
      });
      final bloc = VideoLibraryNavigationBloc(
        libraryId: 705,
        libraryService: _Library()..source = source,
        cacheService: _Cache(),
      );
      addTearDown(bloc.close);
      bloc.add(const FileNavigationSetSortOption(SortOption.nameAsc));
      final first = bloc.stream.firstWhere((state) => state.files.isNotEmpty);
      final done = bloc.stream.firstWhere((state) => !state.isLoading);
      bloc.loadLibrary();
      final preview = await first;
      expect(preview.isLoading, isTrue);
      expect(preview.files.length, lessThan(total));

      final input = bloc.stream.firstWhere((state) => state.gridZoomLevel == 9);
      final discovered = bloc.stream.firstWhere(
        (state) => state.isLoading && state.files.length == total,
      );
      final deliveredAtInput = await Future<int>.delayed(Duration.zero, () {
        bloc.add(const FileNavigationSetGridZoom(9));
        return delivered;
      });
      final inputState = await input;
      final scroll = ScrollVelocityNotifier.instance;
      scroll.updateVelocity(20);
      final scrolling = Timer.periodic(
        const Duration(milliseconds: 25),
        (_) => scroll.updateVelocity(20),
      );
      late bool orderHeldWhileScrolling;
      try {
        await discovered;
        await Future<void>.delayed(const Duration(milliseconds: 180));
        orderHeldWhileScrolling = bloc.state.files.first.path == '$total.test';
      } finally {
        scrolling.cancel();
        scroll.reset();
      }
      final complete = await done;
      expect(deliveredAtInput, lessThan(total));
      expect(inputState.isLoading, isTrue);
      expect(orderHeldWhileScrolling, isTrue);
      expect(complete.files, hasLength(total));
      expect(complete.files.first.path, '1.test');
      expect(complete.gridZoomLevel, 9);
    },
  );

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

  test(
    'a warm date-sorted library is usable before dates are checked again',
    () async {
      final root = await Directory.systemTemp.createTemp('cb-gallery-warm-');
      addTearDown(() => root.delete(recursive: true));
      final newer = File('${root.path}/newer.test');
      final older = File('${root.path}/older.test');
      await newer.create();
      await older.create();
      await newer.setLastModified(DateTime.utc(2025, 1, 2));
      await older.setLastModified(DateTime.utc(2025, 1, 1));
      final initial = VideoLibraryNavigationBloc(
        libraryId: 704,
        libraryService: _Library(),
        cacheService: _Cache()
          ..paths = Stream.fromIterable([older.path, newer.path]),
      );
      final loaded = initial.stream.firstWhere((state) => !state.isLoading);
      initial.loadLibrary();
      expect((await loaded).files.map((file) => file.path), [
        newer.path,
        older.path,
      ]);
      await initial.close();
      await older.setLastModified(DateTime.utc(2025, 1, 3));

      final reopened = VideoLibraryNavigationBloc(
        libraryId: 704,
        libraryService: _Library(),
        cacheService: _Cache(),
      );
      addTearDown(reopened.close);
      final first = reopened.stream.first;
      final updated = reopened.stream.firstWhere(
        (state) => state.files.firstOrNull?.path == older.path,
      );
      reopened.loadLibrary();
      final warm = await first;
      expect(warm.isLoading, isFalse);
      expect(warm.files.map((file) => file.path), [newer.path, older.path]);
      expect((await updated).files.map((file) => file.path), [
        older.path,
        newer.path,
      ]);
    },
  );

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
