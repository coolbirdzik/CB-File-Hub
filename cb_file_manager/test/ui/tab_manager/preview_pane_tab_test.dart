import 'dart:io';

import 'package:cb_file_manager/core/service_locator.dart';
import 'package:cb_file_manager/helpers/core/user_preferences.dart';
import 'package:cb_file_manager/models/database/database_manager.dart';
import 'package:cb_file_manager/models/database/sqlite_database_provider.dart';
import 'package:cb_file_manager/ui/controllers/operation_progress_controller.dart';
import 'package:cb_file_manager/ui/tab_manager/core/tab_manager.dart';
import 'package:cb_file_manager/ui/tab_manager/core/tab_pane_state.dart';
import 'package:cb_file_manager/ui/tab_manager/core/tabbed_folder/tabbed_folder_list_screen.dart';
import 'package:cb_file_manager/ui/widgets/file_pane_layout.dart';
import 'package:cb_file_manager/ui/widgets/file_preview_pane.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../screens/network_browsing/network_recovery_test.dart' show host;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final manager = DatabaseManager.getInstance();
  late Directory root;
  late Directory browsed;

  setUpAll(() async {
    root = await Directory.systemTemp.createTemp('cb-preview-tab-');
    browsed = Directory(p.join(root.path, 'browsed'));
    await Directory(p.join(browsed.path, 'target')).create(recursive: true);
    messenger.setMockMethodCallHandler(
      pathProvider,
      // Supply the database directory and avoid asynchronous perf log writes.
      (call) async => call.method == 'getTemporaryDirectory' ? null : root.path,
    );
    SharedPreferences.setMockInitialValues({});
    await manager.initialize();
    await manager.saveBoolPreference('preview_pane_visible', false);
    await UserPreferences.instance.init();
    locator.registerSingleton(OperationProgressController());
  });

  tearDownAll(() async {
    await locator.reset();
    await manager.close();
    await SqliteDatabaseProvider.closeSharedDatabase();
    messenger.setMockMethodCallHandler(pathProvider, null);
    await root.delete(recursive: true);
  });

  testWidgets(
    'new and rebuilt folder tabs use the correct Preview state on first paint',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final tabs = TabManagerBloc();
      addTearDown(tabs.close);

      Future<String> addTab() async {
        final added = tabs.stream.first;
        tabs.add(AddTab(path: browsed.path));
        await added;
        return tabs.state.activeTabId!;
      }

      Future<void> showTab(String id) => tester.pumpWidget(
        BlocProvider.value(
          value: tabs,
          child: host(
            TabbedFolderListScreen(
              key: ValueKey(id),
              path: browsed.path,
              tabId: id,
            ),
          ),
        ),
      );

      Future<void> finishFolderLoad() async {
        final row = find.text('target');
        for (var attempt = 0; attempt < 100; attempt++) {
          await tester.pump(const Duration(milliseconds: 100));
          if (row.evaluate().isNotEmpty) return;
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
        }
        expect(row, findsWidgets);
      }

      final preview = find.byType(FilePreviewPane);
      final firstTab = await addTab();
      await showTab(firstTab);
      expect(find.byType(FilePaneLayout), findsOneWidget);
      expect(preview, findsNothing);
      await finishFolderLoad();

      TabPaneState.setPreviewVisible(firstTab, false);
      final saved = await tester.runAsync(
        () => UserPreferences.instance.setPreviewPaneVisible(true),
      );
      expect(saved, isTrue);

      final newTab = await addTab();
      expect(newTab, isNot(firstTab));
      await showTab(newTab);
      expect(preview, findsOneWidget);
      await finishFolderLoad();

      final switched = tabs.stream.first;
      tabs.add(SwitchToTab(firstTab));
      await switched;
      await showTab(firstTab);
      expect(preview, findsNothing);
      await finishFolderLoad();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 10));
    },
    skip: !Platform.isWindows && !Platform.isMacOS && !Platform.isLinux,
  );
}
