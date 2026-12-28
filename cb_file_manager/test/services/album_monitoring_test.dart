import 'dart:io';

import 'package:cb_file_manager/models/database/sqlite_database_provider.dart';
import 'package:cb_file_manager/models/objectbox/album.dart';
import 'package:cb_file_manager/services/album_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  final service = AlbumService.instance;
  late Directory root;
  late Directory folder;
  late Directory otherFolder;

  setUpAll(() async {
    root = await Directory.systemTemp.createTemp('cb_album_monitoring_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async => root.path);
    await SqliteDatabaseProvider().initialize();
  });

  setUp(() async {
    folder = await root.createTemp('folder_');
    otherFolder = await root.createTemp('other_');
  });

  tearDown(() async {
    for (final album in await service.getAllAlbums()) {
      await service.deleteAlbum(album.id);
    }
  });

  tearDownAll(() async {
    await service.dispose();
    await SqliteDatabaseProvider.closeSharedDatabase();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    await root.delete(recursive: true);
  });

  Future<Album> createAlbum(String name, Directory source) async =>
      (await service.createAlbum(name: name, directories: [source.path]))!;

  Future<Set<String>> namesIn(Album album) async => {
    for (final file in await service.getAlbumFileInfos(album.id)) file.name,
  };

  /// Lists the album first, so that [name] can only show up in it if the
  /// folder is watched and the cached list is dropped.
  Future<void> expectNoticesNewFile(
    Album album,
    Directory source,
    String name,
  ) async {
    expect(await namesIn(album), isNot(contains(name)));
    await File(p.join(source.path, name)).writeAsBytes([1]);

    final deadline = DateTime.now().add(const Duration(seconds: 10));
    var names = await namesIn(album);
    while (!names.contains(name) && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      names = await namesIn(album);
    }
    expect(names, contains(name));
  }

  Future<void> changeSource(Album album, Directory source) async {
    final config = await service.getAlbumConfig(album.id);
    await service.updateAlbumConfig(config!.copyWith(directories: source.path));
  }

  test('changing one album keeps the other albums monitored', () async {
    final album = await createAlbum('Unchanged', folder);
    final edited = await createAlbum('Edited', otherFolder);

    await changeSource(edited, otherFolder);

    await expectNoticesNewFile(album, folder, 'new.jpg');
  });

  test('an edited album is monitored in its new folder', () async {
    final album = await createAlbum('Moved', folder);

    await changeSource(album, otherFolder);

    await expectNoticesNewFile(album, otherFolder, 'new.jpg');
  });

  test('every album that shares a folder notices its new files', () async {
    final first = await createAlbum('First', folder);
    final second = await createAlbum('Second', folder);

    await expectNoticesNewFile(first, folder, 'for_first.jpg');
    await expectNoticesNewFile(second, folder, 'for_second.jpg');
  });

  test('a shared folder stays monitored until its last album leaves', () async {
    final kept = await createAlbum('Kept', folder);
    final moved = await createAlbum('Moved away', folder);
    final deleted = await createAlbum('Deleted', folder);

    await changeSource(moved, otherFolder);
    await expectNoticesNewFile(kept, folder, 'after_move.jpg');

    await service.deleteAlbum(deleted.id);
    await expectNoticesNewFile(kept, folder, 'after_delete.jpg');
  });
}
