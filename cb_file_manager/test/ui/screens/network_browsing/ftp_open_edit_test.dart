import 'dart:io';

import 'package:cb_file_manager/bloc/network_browsing/network_browsing_bloc.dart';
import 'package:cb_file_manager/design_system/cb_design_system.dart';
import 'package:cb_file_manager/helpers/core/user_preferences.dart';
import 'package:cb_file_manager/models/database/sqlite_database_provider.dart';
import 'package:cb_file_manager/services/network_browsing/network_service_base.dart';
import 'package:cb_file_manager/services/network_browsing/network_service_registry.dart';
import 'package:cb_file_manager/services/network_browsing/sftp_service.dart';
import 'package:cb_file_manager/ui/screens/folder_list/folder_list_state.dart';
import 'package:cb_file_manager/ui/screens/network_browsing/components/remote_edit_coordinator.dart';
import 'package:cb_file_manager/ui/screens/network_browsing/network_browser_screen.dart';
import 'package:cb_file_manager/ui/tab_manager/core/tab_manager.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../services/ssh/memory_transfer_file_system.dart';
import 'network_recovery_test.dart' show host;

const _root = '#network/FTP/user%40server%3A2121';

class _ReplaceFs extends MemoryTransferFileSystem {
  @override
  Future<void> rename(String from, String to) async {
    files[to] = files.remove(from)!;
  }
}

class _FtpFixture extends NetworkServiceBase implements SftpFileAccess {
  @override
  final _ReplaceFs transferFileSystem = _ReplaceFs()
    ..addFile('/config.json', '{"value":1}')
    ..addFile('/untouched.txt', 'unchanged');
  int directoryListings = 0;
  @override
  String get serviceName => 'FTP';
  @override
  String get basePath => 'ftp://user@server:2121';
  @override
  bool get isConnected => true;
  @override
  bool isAvailable() => true;
  @override
  String resolveRemotePath(String path) =>
      path == _root || path == '$_root/' ? '/' : path.substring(_root.length);
  @override
  Future<ConnectionResult> connect({
    required String host,
    required String username,
    String? password,
    int? port,
    Map<String, dynamic>? additionalOptions,
  }) async => ConnectionResult(success: true, connectedPath: basePath);
  @override
  Future<List<FileSystemEntity>> listDirectory(String path) async {
    directoryListings++;
    return [
      for (final entry in await transferFileSystem.list(
        resolveRemotePath(path),
      ))
        File('$_root${entry.path}'),
    ];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory preferencesDirectory;
  const channel = MethodChannel('plugins.flutter.io/path_provider');

  setUpAll(() async {
    preferencesDirectory = await Directory.systemTemp.createTemp(
      'cb-ftp-open-',
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          channel,
          (_) async => preferencesDirectory.path,
        );
    SharedPreferences.setMockInitialValues({});
    await UserPreferences.instance.init();
    await UserPreferences.instance.setNetworkBrowserViewMode(ViewMode.list);
  });

  tearDownAll(() async {
    await SqliteDatabaseProvider.closeSharedDatabase();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    expect(
      preferencesDirectory.parent.absolute.path,
      Directory.systemTemp.absolute.path,
    );
    expect(
      preferencesDirectory.path.split(Platform.pathSeparator).last,
      startsWith('cb-ftp-open-'),
    );
    await preferencesDirectory.delete(recursive: true);
  });

  testWidgets('ordinary FTP JSON double-click registers save monitoring', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1100, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = _FtpFixture();
    final registry = NetworkServiceRegistry.withServices([service]);
    await registry.connect(
      serviceName: 'FTP',
      host: 'server',
      username: 'user',
    );
    final network = NetworkBrowsingBloc(registry: registry);
    final tabs = TabManagerBloc();
    addTearDown(network.close);
    addTearDown(tabs.close);
    final added = tabs.stream.first;
    tabs.add(AddTab(path: '$_root/'));
    await added;
    final opened = <String>[];
    RemoteEditCoordinator? coordinator;
    addTearDown(() async {
      coordinator?.dispose();
      if (opened.isEmpty) return;
      final dir = File(opened.single).parent;
      expect(dir.parent.absolute.path, Directory.systemTemp.absolute.path);
      expect(
        dir.path.split(Platform.pathSeparator).last,
        startsWith('cb-remote-edit-'),
      );
      await dir.delete(recursive: true);
    });
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider.value(value: network),
          BlocProvider.value(value: tabs),
        ],
        child: host(
          Builder(
            builder: (context) {
              coordinator ??= RemoteEditCoordinator.of(
                context,
                openDefault: (path) async {
                  opened.add(path);
                  return true;
                },
                requestAttention: () async {},
              );
              return NetworkBrowserScreen(
                path: '$_root/',
                tabId: tabs.state.activeTabId!,
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final row = find.byKey(const ValueKey('file-list-item-$_root/config.json'));
    for (var i = 0; i < 100 && row.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(row, findsOneWidget);
    await tester.tap(row);
    await tester.pump(const Duration(milliseconds: 70));
    await tester.tap(row);
    for (var i = 0; i < 100 && opened.isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(opened, hasLength(1));
    expect(
      coordinator!.isEditing(service.transferFileSystem, '/config.json'),
      isTrue,
    );
    expect(find.byType(Dialog), findsNothing);
    final listingsBeforeSave = service.directoryListings;
    await tester.runAsync(
      () => File(opened.single).writeAsString('{"value":2}', flush: true),
    );
    final prompt = find.text('Upload the edited version to the FTP server?');
    for (var i = 0; i < 100 && prompt.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 150));
    }
    expect(prompt, findsOneWidget);
    expect(service.transferFileSystem.text('/config.json'), '{"value":1}');
    await tester.tap(find.widgetWithText(CbButton, 'Yes'));
    for (
      var i = 0;
      i < 100 &&
          service.transferFileSystem.text('/config.json') != '{"value":2}';
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(service.transferFileSystem.text('/config.json'), '{"value":2}');
    for (
      var i = 0;
      i < 100 && find.textContaining('Synced with server').evaluate().isEmpty;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.textContaining('Synced with server'), findsOneWidget);
    expect(service.directoryListings, listingsBeforeSave);
    expect(service.transferFileSystem.text('/untouched.txt'), 'unchanged');
    expect(
      service.transferFileSystem.files.keys,
      unorderedEquals(['/config.json', '/untouched.txt']),
    );
    coordinator!.dispose();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 10));
    expect(tester.takeException(), isNull);
  });
}
