import 'dart:io';

import 'package:cb_file_manager/bloc/network_browsing/network_browsing_bloc.dart';
import 'package:cb_file_manager/helpers/core/user_preferences.dart';
import 'package:cb_file_manager/models/database/sqlite_database_provider.dart';
import 'package:cb_file_manager/services/network_browsing/network_service_base.dart';
import 'package:cb_file_manager/services/network_browsing/network_service_registry.dart';
import 'package:cb_file_manager/services/network_browsing/sftp_service.dart';
import 'package:cb_file_manager/ui/screens/folder_list/folder_list_state.dart';
import 'package:cb_file_manager/ui/screens/network_browsing/network_browser_screen.dart';
import 'package:cb_file_manager/ui/tab_manager/core/tab_manager.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../services/ssh/memory_transfer_file_system.dart';
import 'network_recovery_test.dart' show host;

const _root = '#network/FTP/user%40server%3A2121';

class _FtpFixture extends NetworkServiceBase implements SftpFileAccess {
  _FtpFixture({required bool empty}) {
    if (!empty) transferFileSystem.addFile('/existing.txt', 'x');
  }

  @override
  final MemoryTransferFileSystem transferFileSystem =
      MemoryTransferFileSystem();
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
  Future<List<FileSystemEntity>> listDirectory(String path) async => [
    for (final entry in await transferFileSystem.list(resolveRemotePath(path)))
      entry.isDirectory
          ? Directory('$_root${entry.path}')
          : File('$_root${entry.path}'),
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Sends desktop_drop's messages for an OS file drop at [logical]. The
/// Windows plugin reports physical client pixels and desktop_drop divides
/// them by the DPR only there; elsewhere the location is used as is.
Future<void> _nativeDrop(
  WidgetTester tester,
  Offset logical,
  List<String> paths,
) async {
  final physical = Platform.isWindows
      ? logical * tester.view.devicePixelRatio
      : logical;
  const codec = StandardMethodCodec();
  Future<void> send(String method, Object? args) =>
      tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'desktop_drop',
        codec.encodeMethodCall(MethodCall(method, args)),
        (_) {},
      );
  await send('entered', [physical.dx, physical.dy]);
  await tester.pump();
  await send('updated', [physical.dx, physical.dy]);
  await tester.pump();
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

/// A connected FTP browser at DPR 1.5, plus a local file and folder to drop.
class _Harness {
  _Harness(this.tester, this.service, this.file, this.folder);
  final WidgetTester tester;
  final _FtpFixture service;
  final File file;
  final Directory folder;

  MemoryTransferFileSystem get fs => service.transferFileSystem;
  bool get uploaded =>
      fs.text('/tài liệu.txt') == 'hello' && fs.text('/thư mục/a.txt') == 'a';

  static const dragSourceKey = ValueKey('local-drag-source');

  /// Low in the window, below any rows: where users drop into a folder.
  static const dropPoint = Offset(550, 600);

  static Future<_Harness> start(
    WidgetTester tester, {
    bool empty = false,
    bool visible = true,
  }) async {
    tester.view.physicalSize = const Size(1650, 1050);
    tester.view.devicePixelRatio = 1.5;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final source = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('cb-ftp-drop-src-'),
    ))!;
    addTearDown(
      () => tester.runAsync(() async {
        expect(p.basename(source.path), startsWith('cb-ftp-drop-src-'));
        await source.delete(recursive: true);
      }),
    );
    final file = File(p.join(source.path, 'tài liệu.txt'));
    final folder = Directory(p.join(source.path, 'thư mục'));
    await tester.runAsync(() async {
      await file.writeAsString('hello');
      await folder.create();
      await File(p.join(folder.path, 'a.txt')).writeAsString('a');
    });

    final service = _FtpFixture(empty: empty);
    final registry = NetworkServiceRegistry.withServices([service]);
    await registry.connect(serviceName: 'FTP', host: 'server', username: 'u');
    final network = NetworkBrowsingBloc(registry: registry);
    final tabs = TabManagerBloc();
    addTearDown(network.close);
    addTearDown(tabs.close);
    final added = tabs.stream.first;
    tabs.add(AddTab(path: '$_root/'));
    await added;

    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider.value(value: network),
          BlocProvider.value(value: tabs),
        ],
        child: host(
          Stack(
            children: [
              // The tab shell disables tickers of hidden tabs.
              TickerMode(
                enabled: visible,
                child: NetworkBrowserScreen(
                  path: '$_root/',
                  tabId: tabs.state.activeTabId!,
                ),
              ),
              // Stands in for a row of a local file pane.
              Positioned(
                left: 0,
                bottom: 0,
                child: Draggable<List<String>>(
                  data: [file.path, folder.path],
                  feedback: const SizedBox(width: 20, height: 20),
                  child: const SizedBox(
                    key: dragSourceKey,
                    width: 40,
                    height: 40,
                    child: ColoredBox(color: Colors.red),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final upload = find.byKey(const ValueKey('network-browser-upload'));
    await _settle(tester, () => upload.evaluate().isNotEmpty);
    expect(upload, findsOneWidget);
    await _settle(tester, () => false);
    return _Harness(tester, service, file, folder);
  }

  Future<void> finish() async {
    // Let the local read streams close their file handles, then outlive the
    // completion toast.
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pump(const Duration(seconds: 10));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory preferences;
  const channel = MethodChannel('plugins.flutter.io/path_provider');

  setUpAll(() async {
    preferences = await Directory.systemTemp.createTemp('cb-ftp-drop-prefs-');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async => preferences.path);
    SharedPreferences.setMockInitialValues({});
    await UserPreferences.instance.init();
    await UserPreferences.instance.setNetworkBrowserViewMode(ViewMode.list);
  });

  tearDownAll(() async {
    await SqliteDatabaseProvider.closeSharedDatabase();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    expect(p.basename(preferences.path), startsWith('cb-ftp-drop-prefs-'));
    try {
      await preferences.delete(recursive: true);
    } on FileSystemException {
      // The shared database may keep its file open on Windows.
    }
  });

  for (final empty in [false, true]) {
    testWidgets('files and folders dropped from the desktop upload to '
        '${empty ? 'an empty' : 'a'} FTP folder', (tester) async {
      final h = await _Harness.start(tester, empty: empty);
      await _nativeDrop(tester, _Harness.dropPoint, [
        h.file.path,
        h.folder.path,
      ]);
      await _settle(tester, () => h.uploaded);
      expect(h.fs.text('/tài liệu.txt'), 'hello');
      expect(h.fs.text('/thư mục/a.txt'), 'a');
      await h.finish();
    });
  }

  testWidgets('files dragged in from a local pane upload to FTP', (
    tester,
  ) async {
    final h = await _Harness.start(tester);
    final drag = await tester.startGesture(
      tester.getCenter(find.byKey(_Harness.dragSourceKey)),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump(const Duration(milliseconds: 50));
    await drag.moveTo(_Harness.dropPoint - const Offset(20, 20));
    await tester.pump();
    await drag.moveTo(_Harness.dropPoint);
    await tester.pump();
    await drag.up();
    await tester.pump();
    await _settle(tester, () => h.uploaded);
    expect(h.fs.text('/tài liệu.txt'), 'hello');
    expect(h.fs.text('/thư mục/a.txt'), 'a');
    await h.finish();
  });

  testWidgets('a hidden FTP tab ignores a desktop drop', (tester) async {
    final h = await _Harness.start(tester, visible: false);
    await _nativeDrop(tester, _Harness.dropPoint, [h.file.path]);
    await _settle(tester, () => h.fs.text('/tài liệu.txt') != null);
    expect(h.fs.text('/tài liệu.txt'), isNull);
    await h.finish();
  });
}
