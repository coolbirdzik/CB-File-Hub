import 'dart:async';
import 'dart:io';

import 'package:cb_file_manager/models/database/sqlite_database_provider.dart';
import 'package:cb_file_manager/services/video_library_cache_service.dart';
import 'package:cb_file_manager/services/video_library_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory testRoot;
  late Directory mediaRoot;

  setUpAll(() async {
    testRoot = await Directory.systemTemp.createTemp(
      'video-library-live-search-',
    );
    mediaRoot = await Directory(
      path.join(testRoot.path, 'media'),
    ).create(recursive: true);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, (methodCall) async {
          switch (methodCall.method) {
            case 'getApplicationDocumentsDirectory':
            case 'getApplicationSupportDirectory':
            case 'getTemporaryDirectory':
              return testRoot.path;
            default:
              return null;
          }
        });
  });

  tearDownAll(() async {
    await SqliteDatabaseProvider.closeSharedDatabase();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, null);
    await testRoot.delete(recursive: true);
  });

  test(
    'stream includes nested and manual files once, skipping hidden names',
    () async {
      final service = VideoLibraryService();
      final root = await Directory(path.join(testRoot.path, 'stream')).create();
      final nested = await Directory(path.join(root.path, 'nested')).create();
      final video = await File(path.join(nested.path, 'movie.MP4')).create();
      await File(path.join(root.path, '.ignored.mp4')).create();
      await File(path.join(root.path, 'note.txt')).create();
      final manual = await File(path.join(testRoot.path, 'other.mp4')).create();
      final library = (await service.createLibrary(
        name: 'Streaming',
        directories: [root.path, nested.path],
      ))!;
      await service.addFileToLibrary(library.id, video.path);
      await service.addFileToLibrary(library.id, manual.path);
      // Ending a preview early must release its scan and leave the library
      // available for a new reader.
      expect(
        await service
            .streamLibraryFiles(library.id)
            .first
            .timeout(const Duration(seconds: 5)),
        video.path,
      );
      expect(
        await service.streamLibraryFiles(library.id).toList(),
        unorderedEquals([video.path, manual.path]),
      );
    },
  );

  test(
    'cache validation continues past a missing batch and drops duplicates',
    () async {
      final cache = VideoLibraryCacheService.instance;
      final a = await File(path.join(testRoot.path, 'first.mp4')).create();
      final b = File(path.join(testRoot.path, 'last.mp4'));
      await cache.saveFiles(807, [
        a.path,
        for (var i = 0; i < 1200; i++)
          path.join(testRoot.path, 'missing-$i.mp4'),
        b.path,
        a.path,
      ]);
      final entries = StreamIterator(cache.loadCachedFiles(807));
      addTearDown(entries.cancel);
      expect(await entries.moveNext(), isTrue);
      expect(entries.current, a.path);
      // If the entire cache was validated up front the last file would be
      // missing. Create it only after the first result reaches the consumer.
      await b.create();
      expect(await entries.moveNext(), isTrue);
      expect(entries.current, b.path);
      expect(await entries.moveNext(), isFalse);
    },
  );

  test(
    'submitted search can reload videos added after the previous listing',
    () async {
      final service = VideoLibraryService();
      final library = await service.createLibrary(
        name: 'Live search library',
        directories: <String>[mediaRoot.path],
      );
      expect(library, isNotNull);

      final firstVideo = File(path.join(mediaRoot.path, 'holiday-first.mp4'));
      await firstVideo.writeAsBytes(const <int>[0]);
      expect(await service.getLibraryFiles(library!.id), <String>[
        firstVideo.path,
      ]);

      final secondVideo = File(path.join(mediaRoot.path, 'holiday-second.mp4'));
      await secondVideo.writeAsBytes(const <int>[0]);

      final refreshedFiles = await service.getLibraryFiles(library.id);
      expect(
        refreshedFiles,
        containsAll(<String>[firstVideo.path, secondVideo.path]),
      );
      expect(refreshedFiles, hasLength(2));
    },
  );

  for (final (name, saveCount) in [
    ('a rescan', (VideoLibraryService s, int id) => s.refreshLibrary(id)),
    (
      'saving a video count',
      (VideoLibraryService s, int id) => s.updateCachedLibraryVideoCount(id, 1),
    ),
  ]) {
    test('$name keeps settings changed while it runs', () async {
      final service = VideoLibraryService();
      final root = await testRoot.createTemp('settings-');
      await File(path.join(root.path, 'movie.mp4')).create();
      final library = (await service.createLibrary(
        name: 'Settings during $name',
        directories: [root.path],
      ))!;
      final config = (await service.getLibraryConfig(library.id))!;
      expect(config.includeSubdirectories, isTrue);

      final saving = saveCount(service, library.id);
      await service.updateLibraryConfig(
        config.copyWith(includeSubdirectories: false),
      );
      await saving;

      final saved = (await service.getLibraryConfig(library.id))!;
      expect(saved.includeSubdirectories, isFalse);
      expect(saved.fileCount, 1);
      expect(saved.lastScanTime, isNotNull);
    });
  }
}
