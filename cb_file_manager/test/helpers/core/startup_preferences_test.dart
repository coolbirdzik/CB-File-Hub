import 'dart:io';

import 'package:cb_file_manager/helpers/core/user_preferences.dart';
import 'package:cb_file_manager/helpers/files/folder_sort_manager.dart';
import 'package:cb_file_manager/models/database/database_manager.dart';
import 'package:cb_file_manager/models/database/sqlite_database_provider.dart';
import 'package:cb_file_manager/ui/screens/folder_list/folder_display_preferences.dart';
import 'package:cb_file_manager/ui/screens/folder_list/folder_list_state.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final manager = DatabaseManager.getInstance();
  late Directory root;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    root = await Directory.systemTemp.createTemp('startup-prefs-');
    messenger.setMockMethodCallHandler(paths, (_) async => root.path);
    await manager.initialize();
    await manager.saveStringPreference('file_thumbnail_fit_mode', 'contain');
    await manager.saveStringPreference('tag_thumbnail_fit_mode', 'cover');
    await manager.saveBoolPreference('video_thumbnail_viewport_only', false);
    await manager.saveBoolPreference('allow_file_extension_rename', true);
    await manager.saveBoolPreference('drawer_pinned', true);
    await manager.saveBoolPreference('show_home_keyboard_tip_v1', false);
    await manager.saveStringPreference(
      'last_opened_tabs_list',
      '["#home","#torrents"]',
    );
    await manager.saveStringPreference('last_opened_tab_path', '#torrents');
    await manager.saveStringPreference(
      'file_browser_options_v1',
      '{"hidden":false}',
    );
  });

  tearDownAll(() async {
    await manager.close();
    await SqliteDatabaseProvider.closeSharedDatabase();
    messenger.setMockMethodCallHandler(paths, null);
    await root.delete(recursive: true);
  });

  test(
    'concurrent startup callers see all five saved settings together',
    () async {
      final prefs = UserPreferences.instance;
      await Future.wait(
        List.generate(3, (_) async {
          await prefs.init();
          expect(
            prefs.fileThumbnailFitMode.value,
            FileThumbnailFitMode.contain,
          );
          expect(prefs.tagThumbnailFitMode.value, TagThumbnailFitMode.cover);
          expect(prefs.videoThumbnailViewportOnly.value, isFalse);
          expect(prefs.allowFileExtensionRename.value, isTrue);
          expect(prefs.fileBrowserOptions.value.showHidden, isFalse);
        }),
      );
    },
  );

  test('the first shell receives its workspace and layout only once', () async {
    final prefs = UserPreferences.instance;
    await prefs.init();
    final workspace = prefs.takeStartupWorkspace()!;
    expect(workspace.paths, ['#home', '#torrents']);
    expect(workspace.activePath, '#torrents');
    expect(workspace.drawerPinned, isTrue);
    expect(prefs.homeTipLoaded, isTrue);
    expect(prefs.showHomeKeyboardTip.value, isFalse);
    expect(prefs.takeStartupWorkspace(), isNull);
  });

  test(
    'invalid defaults do not discard other settings or persist across reads',
    () async {
      final prefs = UserPreferences.instance;
      await manager.saveIntPreference('view_mode', ViewMode.gridPreview.index);
      await manager.saveIntPreference('sort_option', -1);
      await manager.saveStringPreference('column_visibility', '{bad');
      await manager.saveIntPreference('grid_zoom_level', 3);
      await manager.saveBoolPreference('show_file_tags', false);
      final first = await prefs.getFolderDisplayDefaults();
      expect(first.settings.viewMode, ViewMode.grid);
      expect(first.settings.sortOption, SortOption.nameAsc);
      expect(first.settings.gridZoomLevel, 3);
      expect(first.settings.showFileTags, isFalse);
      expect(
        first.settings.columnVisibility.visibleColumns,
        const ColumnVisibility().visibleColumns,
      );
      await manager.saveIntPreference('sort_option', SortOption.sizeDesc.index);
      await manager.saveStringPreference('show_file_tags', 'false');
      final next = await prefs.getFolderDisplayDefaults();
      expect(next.settings.sortOption, SortOption.sizeDesc);
      expect(next.settings.showFileTags, isTrue);
    },
  );

  test(
    'video library display reads overrides with current global fallbacks',
    () async {
      final prefs = UserPreferences.instance;
      const id = 127;
      await prefs.setViewMode(ViewMode.details);
      await prefs.setSortOption(SortOption.dateDesc);
      await prefs.setGridZoomLevel(7);
      await prefs.setShowFileTags(false);
      await prefs.setVideoLibraryViewMode(id, ViewMode.gridPreview);
      await manager.saveIntPreference('video_library_sort_option_$id', -1);
      final initial = await prefs.getVideoLibraryDisplaySettings(id);
      expect(initial.viewMode, ViewMode.grid);
      expect(initial.sortOption, SortOption.dateDesc);
      expect(initial.gridZoomLevel, 7);
      expect(initial.showFileTags, isFalse);

      await manager.saveIntPreference('video_library_view_mode_$id', -1);
      await prefs.setVideoLibrarySortOption(id, SortOption.nameDesc);
      final updated = await prefs.getVideoLibraryDisplaySettings(id);
      expect(updated.viewMode, ViewMode.details);
      expect(updated.sortOption, SortOption.nameDesc);
    },
  );

  test(
    'writing a preloaded folder before first display keeps its other overrides',
    () async {
      final db = await manager.getDatabase();
      const folder = 'saved';
      await db.insert('folder_display_preferences', {
        'path': folder,
        'view_mode': ViewMode.tiles.index,
        'column_visibility_json': '{"tags":true,"order":["tags"]}',
        'updated_at': 0,
      });
      final displays = FolderDisplayPreferences.instance;
      await displays.warmUp();
      expect(
        await FolderSortManager().saveFolderSortOption(
          folder,
          SortOption.dateDesc,
        ),
        isTrue,
      );
      final cached = displays.cached(folder)!;
      expect(cached.viewMode, ViewMode.tiles);
      expect(cached.sortOption, SortOption.dateDesc);
      expect(cached.columnVisibility.visibleColumns.take(2), [
        DetailsColumn.name,
        DetailsColumn.tags,
      ]);
    },
  );
}
