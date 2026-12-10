import 'dart:io';

import 'package:cb_file_manager/core/service_locator.dart';
import 'package:cb_file_manager/helpers/core/user_preferences.dart';
import 'package:cb_file_manager/ui/controllers/operation_progress_controller.dart';
import 'package:cb_file_manager/models/database/sqlite_database_provider.dart';
import 'package:cb_file_manager/ui/screens/folder_list/folder_list_state.dart';
import 'package:cb_file_manager/ui/tab_manager/core/tab_manager.dart';
import 'package:cb_file_manager/ui/tab_manager/core/tabbed_folder/tabbed_folder_list_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../screens/network_browsing/network_recovery_test.dart' show host;

/// Sends what desktop_drop's Windows plugin sends for an Explorer drop:
/// client-area coordinates in physical pixels.
Future<void> _explorerDrop(
  WidgetTester tester,
  Offset physical,
  List<String> paths,
) async {
  const codec = StandardMethodCodec();
  Future<void> send(String method, Object? args) =>
      tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'desktop_drop',
        codec.encodeMethodCall(MethodCall(method, args)),
        (_) {},
      );
  await send('entered', [physical.dx, physical.dy]);
  await send('updated', [physical.dx, physical.dy]);
  await send('performOperation', paths);
  await tester.pump();
}

Future<void> _settle(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 100 && !done(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory preferences;
  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
  const fileOperations = MethodChannel('cb_file_manager/file_operations');
  final moves = <Map<Object?, Object?>>[];

  setUpAll(() async {
    preferences = await Directory.systemTemp.createTemp('cb-explorer-prefs-');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      pathProvider,
      (_) async => preferences.path,
    );
    // The shell's IFileOperation move; only the request is checked here.
    messenger.setMockMethodCallHandler(fileOperations, (call) async {
      if (call.method == 'moveItems') {
        moves.add(call.arguments as Map<Object?, Object?>);
      }
      return null;
    });
    SharedPreferences.setMockInitialValues({});
    await UserPreferences.instance.init();
    await UserPreferences.instance.setViewMode(ViewMode.list);
    locator.registerSingleton(OperationProgressController());
  });

  tearDownAll(() async {
    await locator.reset();
    await SqliteDatabaseProvider.closeSharedDatabase();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(pathProvider, null);
    messenger.setMockMethodCallHandler(fileOperations, null);
    expect(p.basename(preferences.path), startsWith('cb-explorer-prefs-'));
    try {
      await preferences.delete(recursive: true);
    } on FileSystemException {
      // The shared database may keep its file open on Windows.
    }
  });

  /// A local folder tab at DPR 1.5 with a 300 px side panel to its right,
  /// standing in for the AI chat panel.
  Future<({Directory browsed, File dragged, ValueNotifier<bool> visible})>
  pumpFolder(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1650, 1050);
    tester.view.devicePixelRatio = 1.5;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final root = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('cb-explorer-drop-'),
    ))!;
    addTearDown(
      () => tester.runAsync(() async {
        expect(p.basename(root.path), startsWith('cb-explorer-drop-'));
        await root.delete(recursive: true);
      }),
    );
    final browsed = Directory(p.join(root.path, 'browsed'));
    final dragged = File(p.join(root.path, 'outside', 'dropped.txt'));
    await tester.runAsync(() async {
      await Directory(p.join(browsed.path, 'target')).create(recursive: true);
      await dragged.create(recursive: true);
    });

    final tabs = TabManagerBloc();
    addTearDown(tabs.close);
    final added = tabs.stream.first;
    tabs.add(AddTab(path: browsed.path));
    await added;
    final visible = ValueNotifier(true);
    addTearDown(visible.dispose);
    await tester.pumpWidget(
      BlocProvider.value(
        value: tabs,
        child: host(
          Row(
            children: [
              Expanded(
                child: ValueListenableBuilder<bool>(
                  valueListenable: visible,
                  builder: (_, enabled, child) =>
                      TickerMode(enabled: enabled, child: child!),
                  child: TabbedFolderListScreen(
                    path: browsed.path,
                    tabId: tabs.state.activeTabId!,
                  ),
                ),
              ),
              const SizedBox(
                key: ValueKey('side-panel'),
                width: 300,
                child: ColoredBox(color: Colors.white),
              ),
            ],
          ),
        ),
      ),
    );
    final row = find.text('target');
    await _settle(tester, () => row.evaluate().isNotEmpty);
    expect(row, findsWidgets);
    return (browsed: browsed, dragged: dragged, visible: visible);
  }

  // The folder scanner keeps static state, so one widget test covers all
  // cases on a single mounted tab. Explorer drops into local tabs, and the
  // shell move they request, exist only on Windows.
  testWidgets(
    'Explorer drops reach only the visible folder pane under them',
    skip: !Platform.isWindows,
    (tester) async {
      final fixture = await pumpFolder(tester);
      final folderRow = tester.getCenter(find.text('target').first) * 1.5;

      // A drop on the side panel is not a move into this folder.
      await _explorerDrop(
        tester,
        tester.getCenter(find.byKey(const ValueKey('side-panel'))) * 1.5,
        [fixture.dragged.path],
      );
      await _settle(tester, () => moves.isNotEmpty);
      expect(moves, isEmpty);

      // A drop on a folder row moves into that folder.
      await _explorerDrop(tester, folderRow, [fixture.dragged.path]);
      await _settle(tester, () => moves.isNotEmpty);
      expect(moves, hasLength(1));
      expect(moves.single['sources'], [fixture.dragged.path]);
      expect(
        moves.single['destination'],
        p.join(fixture.browsed.path, 'target'),
      );
      moves.clear();
      await tester.pump(const Duration(seconds: 10));

      // A drop below the rows moves into the open folder.
      await _explorerDrop(tester, const Offset(500, 600) * 1.5, [
        fixture.dragged.path,
      ]);
      await _settle(tester, () => moves.isNotEmpty);
      expect(moves, hasLength(1));
      expect(moves.single['destination'], fixture.browsed.path);
      moves.clear();
      await tester.pump(const Duration(seconds: 10));

      // A hidden tab stays mounted at the same bounds but must not take it.
      fixture.visible.value = false;
      await tester.pump();
      await _explorerDrop(tester, folderRow, [fixture.dragged.path]);
      await _settle(tester, () => moves.isNotEmpty);
      expect(moves, isEmpty);
      await tester.pump(const Duration(seconds: 10));
    },
  );
}
