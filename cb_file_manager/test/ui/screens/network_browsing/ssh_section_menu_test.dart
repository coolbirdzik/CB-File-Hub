import 'package:cb_file_manager/design_system/cb_design_system.dart';
import 'package:cb_file_manager/services/ssh/local_ssh_discovery.dart';
import 'package:cb_file_manager/services/ssh/ssh_profile_store.dart';
import 'package:cb_file_manager/services/ssh/ssh_tunnel_manager.dart';
import 'package:cb_file_manager/ui/components/common/grid_list_collection.dart';
import 'package:cb_file_manager/ui/screens/ssh/ssh_host_sort.dart';
import 'package:cb_file_manager/ui/screens/ssh/ssh_section.dart';
import 'package:cb_file_manager/ui/screens/ssh/ssh_workspace_screen.dart';
import 'package:cb_file_manager/ui/tab_manager/core/tab_manager.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../services/ssh/fake_tunnel_link.dart';
import 'network_recovery_test.dart' show host;
import 'ssh_connection_dialog_test.dart' show FixtureSshDiscovery;

/// Each workspace section answers a right-click like the host collection:
/// a row with its own commands, empty space with the section's.
void main() {
  String? clipboard;
  setUp(() {
    clipboard = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboard = (call.arguments as Map)['text'] as String?;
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

  Future<({SshProfileStore store, SshTunnelManager tunnels})> pumpSection(
    WidgetTester tester,
    SshSection section,
  ) async {
    tester.view.physicalSize = const Size(1200, 650);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = SshProfileStore();
    final link = FakeTunnelLink();
    final tunnels = SshTunnelManager(
      store,
      connect: (_, {trustPrompt, onCancelable}) async => link,
    );
    addTearDown(tunnels.dispose);
    final port = (await tester.runAsync(freePort))!;
    await store.saveProfile(
      const SshProfile(id: 'p', name: 'Dev', host: 'dev.test', username: 'u'),
    );
    await store.saveKey(SshStoredKey.generate('Work key'));
    await store.saveProxy(
      const SshProxy(
        id: 'x',
        name: 'Office proxy',
        type: SshProxyType.socks5,
        host: 'proxy.test',
        port: 1080,
      ),
    );
    await store.trust('dev.test', 22, 'SHA256:fixture');
    await store.saveForward(
      SshForward(
        id: 'db',
        name: 'Database',
        profileId: 'p',
        type: SshForwardType.local,
        bindPort: port,
        targetHost: 'localhost',
        targetPort: 5432,
      ),
    );
    final tabs = TabManagerBloc();
    addTearDown(tabs.close);
    final change = tabs.stream.first;
    tabs.add(AddTab(path: section.path));
    await change;
    final view = GridListViewController();
    final sort = SshHostSortController();
    addTearDown(view.dispose);
    addTearDown(sort.dispose);
    await tester.pumpWidget(
      BlocProvider.value(
        value: tabs,
        child: host(
          SshWorkspaceScreen(
            tabId: tabs.state.activeTabId!,
            section: section,
            store: store,
            tunnels: tunnels,
            viewController: view,
            sortController: sort,
            discovery: FixtureSshDiscovery(
              Future.value(const LocalSshSnapshot()),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (store: store, tunnels: tunnels);
  }

  Future<void> rightClickEmpty(WidgetTester tester) async {
    final list = tester.getRect(find.byType(ListView));
    await tester.tapAt(
      list.bottomCenter - const Offset(0, 24),
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
  }

  Future<void> rightClick(WidgetTester tester, String text) async {
    await tester.tap(find.text(text), buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
  }

  Future<void> close(WidgetTester tester) async {
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
  }

  void expectMenu(List<String> shown, List<String> hidden) {
    for (final label in shown) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    for (final label in hidden) {
      expect(find.text(label), findsNothing, reason: label);
    }
  }

  testWidgets('keys: empty space adds keys, a key copies or deletes', (
    tester,
  ) async {
    final (:store, tunnels: _) = await pumpSection(tester, SshSection.keys);
    await rightClickEmpty(tester);
    expectMenu(
      ['Generate Ed25519 key', 'Import private key', 'Refresh'],
      ['Copy public key'],
    );
    await close(tester);
    await rightClick(tester, 'Work key');
    expectMenu(['Copy public key', 'Delete'], ['Refresh']);
    await tester.tap(find.text('Copy public key'));
    await tester.pumpAndSettle();
    expect(clipboard, store.keys.single.publicKey);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('proxies: empty space adds proxies, a proxy edits or deletes', (
    tester,
  ) async {
    final (:store, tunnels: _) = await pumpSection(tester, SshSection.proxies);
    await rightClickEmpty(tester);
    expectMenu(
      ['Add proxy', 'Import from another app', 'Refresh'],
      ['Edit', 'Delete'],
    );
    await close(tester);
    await rightClick(tester, 'Office proxy');
    expectMenu(['Edit', 'Delete'], ['Refresh']);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(CbButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(store.proxies, isEmpty);
  });

  testWidgets('known hosts: a trusted host can be forgotten from its menu', (
    tester,
  ) async {
    final (:store, tunnels: _) = await pumpSection(
      tester,
      SshSection.knownHosts,
    );
    await rightClickEmpty(tester);
    expectMenu(['Refresh'], ['Forget trusted host']);
    await close(tester);
    await rightClick(tester, 'dev.test:22');
    expectMenu(['Forget trusted host'], ['Refresh']);
    await tester.tap(find.text('Forget trusted host'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(CbButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(store.knownHosts, isEmpty);
  });

  testWidgets('forwards: empty space adds one, a rule starts from its menu', (
    tester,
  ) async {
    final (store: _, :tunnels) = await pumpSection(tester, SshSection.forwards);
    await rightClickEmpty(tester);
    expectMenu(['Add forward', 'Refresh'], ['Delete']);
    await close(tester);
    await rightClick(tester, 'Database');
    expectMenu(['Edit', 'Delete'], ['Refresh', 'Add forward']);
    // The menu's Start sits beside the row's own Start button.
    expect(find.text('Start'), findsNWidgets(2));
    await tester.tap(find.text('Start').last);
    // The menu runs its command after it has closed; binding the local port
    // is real I/O.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pumpAndSettle();
    expect(tunnels.state('db').status, SshTunnelStatus.running);
    expect(find.text('Stop'), findsOneWidget);
    // Running, the menu offers Stop in Start's place.
    await rightClick(tester, 'Database');
    expect(find.text('Stop'), findsNWidgets(2));
    await tester.tap(find.text('Stop').last);
    await tester.pumpAndSettle();
    expect(tunnels.state('db').status, SshTunnelStatus.stopped);
    expect(find.text('Start'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
