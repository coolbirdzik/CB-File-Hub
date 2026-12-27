import 'dart:io';
import 'package:cb_file_manager/ui/widgets/tag_input_helpers.dart';

import 'package:cb_file_manager/helpers/tags/tag_manager.dart';
import 'package:cb_file_manager/models/database/database_manager.dart';
import 'package:cb_file_manager/models/database/sqlite_database_provider.dart';
import 'package:cb_file_manager/ui/screens/folder_list/bloc/file_navigation_bloc.dart';
import 'package:cb_file_manager/ui/screens/folder_list/bloc/tag_search_bloc.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory root;
  late DatabaseManager manager;

  setUpAll(() async {
    root = await Directory.systemTemp.createTemp('cb_assignment_');
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async => root.path);
    await TagManager.initialize();
    manager = DatabaseManager.getInstance();
  });
  tearDownAll(() async {
    await manager.close();
    await SqliteDatabaseProvider.closeSharedDatabase();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    await root.delete(recursive: true);
  });
  setUp(() async {
    final db = await manager.getDatabase();
    await db.delete('file_tags');
    TagManager.clearCache();
  });

  test('large catalog preserves matching and the first ten ranks', () async {
    final tags = {
      'Ảnh',
      'Anh',
      'Ảnh_đẹp',
      for (var i = 1200; i > 0; i--) 'Album ảnh $i',
    };
    final index = await TagSuggestionIndex.build(tags);
    expect(index.matches('dep anh'), ['Ảnh_đẹp']);
    final matches = index.matches('anh');
    expect(
      rankTagSuggestions(matches, 'anh', limit: 10),
      rankTagSuggestions(tags, 'anh').take(10),
    );
  });

  test(
    'common selection respects empty files and merges one committed change',
    () async {
      await manager.setTagsForFile('one', ['Work', 'private']);
      await manager.setTagsForFile('two', ['work', 'new']);
      expect(await TagManager.commonTags(['one', 'none']), isEmpty);
      final common = await TagManager.commonTags(['one', 'two']);
      expect(common, ['Work']);
      await manager.addTagToFile('one', 'concurrent');
      final navigation = FileNavigationBloc();
      final bloc = TagSearchBloc(navigationBloc: navigation);
      final states = <TagSearchState>[];
      final events = <String>[];
      final sub = bloc.stream.listen(states.add);
      final changes = TagManager.onTagChanged.listen(events.add);
      addTearDown(() async {
        await changes.cancel();
        await sub.cancel();
        await bloc.close();
        await navigation.close();
      });
      final result = await TagManager.saveTagSelection(
        ['one', 'two', 'one'],
        common,
        ['new'],
      );
      expect(result, (added: 1, removed: 2));
      expect(await manager.getTagsForFile('one'), [
        'private',
        'concurrent',
        'new',
      ]);
      expect(await manager.getTagsForFile('two'), ['new']);
      expect(
        await TagManager.getTags('one'),
        await manager.getTagsForFile('one'),
      );
      expect(events, ['global:tag_updated']);
      expect(states, hasLength(1));
      expect(
        states.single.fileTags,
        await manager.getTagsForFiles(['one', 'two']),
      );
      expect(states.single.isLoading, isFalse);
      await TagManager.saveTagSelection(['one'], ['new'], ['new']);
      await Future<void>.delayed(Duration.zero);
      expect(events, hasLength(1));
    },
  );

  test(
    'single save publishes once and removes the last tag from cache',
    () async {
      await manager.setTagsForFile('one', ['tag']);
      final original = await TagManager.commonTags(['one']);
      final events = <String>[];
      final sub = TagManager.onTagChanged.listen(events.add);
      addTearDown(sub.cancel);
      await TagManager.saveTagSelection(['one'], original, []);
      expect(await manager.getTagsForFile('one'), isEmpty);
      expect(await TagManager.getTags('one'), isEmpty);
      expect(events, ['preserve_scroll:one']);
    },
  );

  test(
    'bulk save crosses SQLite chunks and counts exact popular tags',
    () async {
      final paths = List.generate(520, (i) => 'file-$i');
      await manager.setTagsForFile('other', ['workshop']);
      final result = await TagManager.saveTagSelection(paths, [], ['work']);
      expect(result, (added: 520, removed: 0));
      expect(await manager.getTagsForFile(paths.last), ['work']);
      expect(await TagManager.instance.getPopularTags(limit: 1), {'work': 520});
      expect(await TagManager.getRecentTags(limit: 1), ['work']);
    },
  );

  test(
    'a rejected row rolls back earlier batches without publishing or changing cache',
    () async {
      final db = await manager.getDatabase();
      final paths = List.generate(501, (i) => 'file-$i');
      await manager.setTagsForFile(paths.first, ['original']);
      expect(await TagManager.getTags(paths.first), ['original']);
      await db.execute(
        "CREATE TEMP TRIGGER reject_edit BEFORE INSERT ON file_tags WHEN NEW.file_path = 'file-500' BEGIN SELECT RAISE(FAIL, 'rejected'); END",
      );
      final events = <String>[];
      final sub = TagManager.onTagChanged.listen(events.add);
      try {
        await expectLater(
          TagManager.saveTagSelection(paths, [], ['fail']),
          throwsA(anything),
        );
        expect(await manager.getTagsForFile(paths.first), ['original']);
        expect(await manager.getTagsForFile(paths[499]), isEmpty);
        expect(await TagManager.getTags(paths.first), ['original']);
        expect(events, isEmpty);
      } finally {
        await sub.cancel();
        await db.execute('DROP TRIGGER reject_edit');
      }
    },
  );
}
