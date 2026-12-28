import 'dart:io';

import 'package:cb_file_manager/models/database/sqlite_database_provider.dart';
import 'package:cb_file_manager/models/objectbox/album.dart';
import 'package:cb_file_manager/models/objectbox/album_config.dart';
import 'package:cb_file_manager/services/album_file_scanner.dart';
import 'package:cb_file_manager/services/album_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  final provider = SqliteDatabaseProvider();
  late Directory root;
  late Directory source;
  late String topImage;
  late String nestedImage;

  setUpAll(() async {
    root = await Directory.systemTemp.createTemp('cb_album_background_scan_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async => root.path);
    await provider.initialize();

    source = await Directory(p.join(root.path, 'source')).create();
    topImage = p.join(source.path, 'top.jpg');
    nestedImage = p.join(source.path, 'nested', 'nested.jpg');
    await Directory(p.dirname(nestedImage)).create();
    await File(topImage).writeAsBytes([1]);
    await File(nestedImage).writeAsBytes([2]);
  });

  tearDownAll(() async {
    await AlbumService.instance.dispose();
    await SqliteDatabaseProvider.closeSharedDatabase();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    await root.delete(recursive: true);
  });

  AlbumConfig sourceConfig({required bool recursive, int albumId = 0}) =>
      AlbumConfig(
        albumId: albumId,
        includeSubdirectories: recursive,
        fileExtensions: '.jpg',
        directories: source.path,
      );

  test(
    'the scan after creation keeps settings saved in the meantime',
    () async {
      final service = AlbumService.instance;
      final album = await service.createAlbum(
        name: 'Edited before its first scan',
        directories: [source.path],
        config: sourceConfig(recursive: false),
      );
      final created = await service.getAlbumConfig(album!.id);
      await service.updateAlbumConfig(
        created!.copyWith(includeSubdirectories: true),
      );

      // The scan is finished once it has recorded its statistics.
      final deadline = DateTime.now().add(const Duration(seconds: 20));
      var config = await service.getAlbumConfig(album.id);
      while (config?.lastScanTime == null &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        config = await service.getAlbumConfig(album.id);
      }

      expect(config!.lastScanTime, isNotNull);
      expect(config.includeSubdirectories, isTrue);
      expect(config.fileCount, 2);
      final files = await service.getAlbumFileInfos(album.id);
      expect(files.map((file) => file.path).toSet(), {topImage, nestedImage});
    },
  );

  group('a scan that was running when the cache was cleared', () {
    final scanner = AlbumFileScanner.instance;
    final album = Album(name: 'Scanner cache')..id = 987654;

    for (final (name, clear) in [
      ('clearCache', () => scanner.clearCache(album.id)),
      ('clearAllCache', scanner.clearAllCache),
    ]) {
      test('does not cache its file list ($name)', () async {
        scanner.clearCache(album.id);
        final outdated = scanner.scanAlbumFiles(
          album,
          sourceConfig(recursive: false),
        );
        clear();
        expect((await outdated).map((file) => file.path), [topImage]);

        final files = await scanner.scanAlbumFiles(
          album,
          sourceConfig(recursive: true),
        );
        expect(files.map((file) => file.path).toSet(), {topImage, nestedImage});
      });

      test('does not cache its image count ($name)', () async {
        scanner.clearCache(album.id);
        final outdated = scanner.countAlbumImages(
          album,
          sourceConfig(recursive: false),
        );
        clear();
        expect(await outdated, 1);

        expect(
          await scanner.countAlbumImages(album, sourceConfig(recursive: true)),
          2,
        );
      });
    }
  });

  test('an undisturbed scan is still cached', () async {
    final scanner = AlbumFileScanner.instance;
    final album = Album(name: 'Cached')..id = 987655;
    final config = sourceConfig(recursive: true);

    final files = await scanner.scanAlbumFiles(album, config);
    expect(await scanner.scanAlbumFiles(album, config), same(files));
  });
}
