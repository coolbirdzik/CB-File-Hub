import 'package:cb_file_manager/design_system/cb_design_system.dart';
import 'package:cb_file_manager/ui/components/common/file_view_shell.dart';
import 'package:cb_file_manager/services/ssh/local_ssh_discovery.dart';
import 'package:cb_file_manager/services/ssh/ssh_profile_store.dart';
import 'package:cb_file_manager/ui/components/common/grid_list_collection.dart';
import 'package:cb_file_manager/ui/screens/folder_list/folder_list_state.dart';
import 'package:cb_file_manager/ui/screens/ssh/ssh_host_list_item.dart';
import 'package:cb_file_manager/ui/screens/ssh/ssh_host_sort.dart';
import 'package:cb_file_manager/ui/screens/ssh/ssh_section.dart';
import 'package:cb_file_manager/ui/screens/ssh/ssh_workspace_screen.dart';
import 'package:cb_file_manager/ui/tab_manager/core/tab_manager.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';

import 'network_recovery_test.dart' show host;
import 'ssh_connection_dialog_test.dart' show FixtureSshDiscovery;

class _CountingSort extends SshHostSortController {
  int comparisons = 0;
  @override
  int compare(SshProfile a, SshProfile b) {
    comparisons++;
    return super.compare(a, b);
  }
}

void main() {
  String? clipboard;
  setUp(() {
    clipboard = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboard = (call.arguments as Map)['text'] as String?;
          }
          if (call.method == 'Clipboard.getData') {
            return clipboard == null ? null : {'text': clipboard};
          }
          return null;
        });
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  Future<SshProfileStore> pumpWorkspace(
    WidgetTester tester,
    ViewMode mode, {
    SshHostSortController? sort,
  }) async {
    tester.view.physicalSize = const Size(1200, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = SshProfileStore();
    for (final name in ['Alpha', 'Beta', 'Gamma']) {
      await store.saveProfile(
        SshProfile(
          id: name,
          name: name,
          host: '$name.example.test',
          username: 'user',
          password: 'secret',
          port: 2222,
          group: 'Work',
        ),
      );
    }
    final tabs = TabManagerBloc();
    addTearDown(tabs.close);
    final added = tabs.stream.first;
    tabs.add(AddTab(path: '#ssh'));
    await added;
    final view = GridListViewController(
      supportedModes: SshWorkspaceScreen.viewModes,
    );
    await view.select(mode);
    addTearDown(view.dispose);
    await tester.pumpWidget(
      BlocProvider.value(
        value: tabs,
        child: host(
          SshWorkspaceScreen(
            tabId: tabs.state.activeTabId!,
            store: store,
            viewController: view,
            sortController: sort ?? SshHostSortController(),
            discovery: FixtureSshDiscovery(
              Future.value(const LocalSshSnapshot()),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return store;
  }

  Set<String> selected(WidgetTester tester) => tester
      .widgetList<SshHostListItem>(find.byType(SshHostListItem))
      .where((item) => item.isSelected)
      .map((item) => item.name)
      .toSet();

  Future<void> chord(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(key);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
  }

  testWidgets('dragging selection does not re-sort the host collection', (
    tester,
  ) async {
    final sort = _CountingSort();
    await pumpWorkspace(tester, ViewMode.grid, sort: sort);
    final before = sort.comparisons;
    expect(before, greaterThan(0));
    final area = tester.getRect(
      find.byKey(const ValueKey('grid-list-collection-grid')),
    );
    final gesture = await tester.startGesture(
      area.bottomRight - const Offset(12, 12),
      kind: PointerDeviceKind.mouse,
    );
    for (final point in [area.center, area.topLeft + const Offset(1, 1)]) {
      await gesture.moveTo(point);
      await tester.pump();
    }
    await gesture.up();
    await tester.pumpAndSettle();
    expect(selected(tester), {'Alpha', 'Beta', 'Gamma'});
    expect(sort.comparisons, before);
    expect(tester.takeException(), isNull);
  });

  for (final mode in [ViewMode.list, ViewMode.details, ViewMode.grid]) {
    testWidgets('SSH ${mode.name} empty space has its own context menu', (
      tester,
    ) async {
      await pumpWorkspace(tester, mode);
      final area = tester.getRect(
        find.byWidgetPredicate((w) => w is GridListCollection),
      );
      await tester.tapAt(
        area.bottomRight - const Offset(24, 24),
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();
      for (final label in ['View mode', 'Sort by', 'Add host', 'Refresh']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      // Host commands belong to the host card's menu only.
      expect(find.text('Copy SSH link'), findsNothing);
      await tester.tap(find.text('Select All'));
      await tester.pumpAndSettle();
      expect(selected(tester), {'Alpha', 'Beta', 'Gamma'});
      // The keyboard still acts on what the menu selected.
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(CbButton, 'Delete'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      // With hosts selected, empty space also acts on the selection.
      await tester.tapAt(
        area.bottomRight - const Offset(24, 24),
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(CbButton, 'Delete'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      // A host card still opens its own menu, not the empty-space one.
      await tester.tap(find.text('Alpha'), buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();
      expect(find.text('Copy SSH link'), findsOneWidget);
      expect(find.text('Add host'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      // So does a section folder: it opens, it is not empty space.
      final keys = find.byKey(const ValueKey('ssh-section-keys'));
      await tester.tap(keys, buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();
      expect(find.text('Add host'), findsNothing);
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      final tabs = tester
          .element(find.byType(SshWorkspaceScreen))
          .read<TabManagerBloc>();
      expect(tabs.state.activeTab?.path, SshSection.keys.path);
      expect(tester.takeException(), isNull);
    });
    testWidgets('SSH ${mode.name} copies a complete command for a saved key', (
      tester,
    ) async {
      final store = await pumpWorkspace(tester, mode);
      final key = SshStoredKey.generate('Work');
      await store.saveKey(key);
      final profile = store.profiles.firstWhere((p) => p.id == 'Alpha');
      await store.saveProfile(
        SshProfile.fromJson({...profile.toJson(), 'keyId': key.id}),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Alpha'), buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy SSH command'));
      await tester.pumpAndSettle();
      expect(clipboard, contains(base64Encode(utf8.encode(key.pem))));
      expect(clipboard, contains('IdentitiesOnly=yes'));
      expect(clipboard, isNot(contains('secret')));
      expect(
        find.text(
          'Copied command with private key. Paste only into a trusted terminal.',
        ),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Alpha'), buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy SSH link'));
      await tester.pumpAndSettle();
      expect(clipboard, 'ssh://user@alpha.example.test:2222');
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    });
    for (final command in [false, true]) {
      testWidgets(
        'SSH ${mode.name} copies ${command ? 'command' : 'link'} to system clipboard',
        (tester) async {
          final store = await pumpWorkspace(tester, mode);
          await tester.tap(find.text('Alpha'), buttons: kSecondaryMouseButton);
          await tester.pumpAndSettle();
          await tester.tap(
            find.text(command ? 'Copy SSH command' : 'Copy SSH link'),
          );
          await tester.pumpAndSettle();
          final copied = await Clipboard.getData(Clipboard.kTextPlain);
          expect(
            copied?.text,
            command
                ? "ssh -p 2222 -l 'user' -- 'Alpha.example.test'"
                : 'ssh://user@alpha.example.test:2222',
          );
          expect(store.profiles, hasLength(3));
          expect(copied?.text, isNot(contains('secret')));
          await tester.pump(const Duration(seconds: 3));
          await tester.pumpAndSettle();
        },
      );
    }
    testWidgets(
      'SSH ${mode.name} context Delete keeps the complete selection',
      (tester) async {
        final store = await pumpWorkspace(tester, mode);
        await tester.tap(find.text('Alpha'));
        await tester.pumpAndSettle();
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.tap(find.text('Beta'));
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();
        expect(selected(tester), {'Alpha', 'Beta'});
        await tester.tap(find.text('Alpha'), buttons: kSecondaryMouseButton);
        await tester.pumpAndSettle();
        expect(selected(tester), {'Alpha', 'Beta'});
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();
        expect(store.profiles.length, 3);
        await tester.tap(find.widgetWithText(CbButton, 'Delete'));
        await tester.pumpAndSettle();
        expect(store.profiles.map((p) => p.name), ['Gamma']);
      },
    );

    for (final keyboard in [false, true]) {
      testWidgets(
        'SSH ${mode.name} ${keyboard ? 'key after toolbar focus' : 'toolbar Delete'} removes both selected hosts',
        (tester) async {
          final store = await pumpWorkspace(tester, mode);
          await tester.tap(find.text('Alpha'));
          await tester.pumpAndSettle();
          await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
          await tester.tap(find.text('Beta'));
          await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
          await tester.pumpAndSettle();
          final toolbar = find.byKey(const ValueKey('ssh-delete-selection'));
          if (keyboard) {
            Focus.of(
              tester.element(
                find.descendant(of: toolbar, matching: find.byType(Icon)).first,
              ),
            ).requestFocus();
            await tester.pump();
            await tester.sendKeyEvent(LogicalKeyboardKey.delete);
          } else {
            await tester.tap(toolbar);
          }
          await tester.pumpAndSettle();
          expect(store.profiles.length, 3);
          await tester.tap(find.widgetWithText(CbButton, 'Delete'));
          await tester.pumpAndSettle();
          expect(store.profiles.map((p) => p.name), ['Gamma']);
        },
      );
    }
    testWidgets('SSH ${mode.name} supports Ctrl/Shift and select all', (
      tester,
    ) async {
      await pumpWorkspace(tester, mode);
      await tester.tap(find.text('Alpha'));
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.tap(find.text('Beta'));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(selected(tester), {'Alpha', 'Beta'});
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.tap(find.text('Gamma'));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(selected(tester), {'Beta', 'Gamma'});
      await chord(tester, LogicalKeyboardKey.keyA);
      expect(selected(tester), {'Alpha', 'Beta', 'Gamma'});
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(selected(tester), isEmpty);
    });

    testWidgets('SSH ${mode.name} rectangle selects multiple hosts', (
      tester,
    ) async {
      await pumpWorkspace(tester, mode);
      final area = tester.getRect(
        find.byKey(ValueKey('grid-list-collection-${mode.name}')),
      );
      final gesture = await tester.startGesture(
        area.bottomRight - const Offset(12, 12),
        kind: PointerDeviceKind.mouse,
      );
      await gesture.moveTo(area.topLeft + const Offset(1, 1));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();
      expect(selected(tester), {'Alpha', 'Beta', 'Gamma'});
    });
  }

  testWidgets(
    'SSH view scale resizes cards, changes layout, and retains selection',
    (tester) async {
      await pumpWorkspace(tester, ViewMode.grid);
      await tester.tap(find.text('Alpha'));
      await tester.pumpAndSettle();
      final before = tester.getSize(find.byKey(const ValueKey('Alpha'))).width;
      FileViewShell shell() => tester
          .widgetList<FileViewShell>(find.byType(FileViewShell))
          .singleWhere((s) => s.onViewScaleDelta != null);
      shell().onViewScaleDelta!(1);
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byKey(const ValueKey('Alpha'))).width,
        greaterThan(before),
      );
      expect(selected(tester), {'Alpha'});
      for (var i = 0; i < 30; i++) {
        shell().onViewScaleDelta!(-1);
        await tester.pumpAndSettle();
      }
      expect(
        find.byKey(const ValueKey('grid-list-collection-details')),
        findsOneWidget,
      );
      expect(selected(tester), {'Alpha'});
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'SSH copies profiles with credentials and confirms bulk deletion',
    (tester) async {
      final store = await pumpWorkspace(tester, ViewMode.list);
      await tester.tap(find.text('Alpha'));
      await tester.pumpAndSettle();
      await chord(tester, LogicalKeyboardKey.keyA);
      await chord(tester, LogicalKeyboardKey.keyC);
      await chord(tester, LogicalKeyboardKey.keyV);
      expect(store.profiles.length, 6);
      final duplicate = store.profiles.singleWhere(
        (p) => p.name == 'Alpha (2)',
      );
      expect(duplicate.id, isNot('Alpha'));
      expect(duplicate.password, 'secret');
      expect(duplicate.port, 2222);
      expect(duplicate.group, 'Work');
      await chord(tester, LogicalKeyboardKey.keyA);
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      expect(store.profiles.length, 6);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(store.profiles.length, 6);
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(CbButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(store.profiles, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('SSH cut keeps the original until paste and Escape cancels it', (
    tester,
  ) async {
    final store = await pumpWorkspace(tester, ViewMode.list);
    await tester.tap(find.text('Alpha'));
    await tester.pumpAndSettle();
    await chord(tester, LogicalKeyboardKey.keyX);
    expect(store.profiles.length, 3);
    await chord(tester, LogicalKeyboardKey.keyV);
    expect(store.profiles.map((p) => p.id), ['Alpha', 'Beta', 'Gamma']);
    await chord(tester, LogicalKeyboardKey.keyX);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await chord(tester, LogicalKeyboardKey.keyV);
    expect(store.profiles.length, 3);
  });
}
