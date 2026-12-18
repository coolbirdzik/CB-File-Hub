import 'dart:io';

import 'package:cb_file_manager/config/languages/app_localizations_delegate.dart';
import 'package:cb_file_manager/services/app_insights/app_insights_models.dart';
import 'package:cb_file_manager/services/app_insights/windows_app_inventory_service.dart';
import 'package:cb_file_manager/services/disk_cleaner/cleaner_models.dart';
import 'package:cb_file_manager/services/disk_cleaner/disk_cleaner_service.dart';
import 'package:cb_file_manager/services/disk_cleaner/disk_tree_node.dart';
import 'package:cb_file_manager/services/disk_cleaner/full_disk_scan_isolate.dart';
import 'package:cb_file_manager/ui/screens/cb_agent_cleaner/cb_agent_cleaner_screen.dart';
import 'package:cb_file_manager/ui/screens/cb_agent_cleaner/cleaner_modified_date.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalMaterialLocalizations, GlobalCupertinoLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

class _EmptyInventory extends WindowsAppInventoryService {
  @override
  Future<InstalledAppInventoryResult> loadInventory({
    void Function(InstalledAppInventoryResult)? onSnapshot,
  }) async => const InstalledAppInventoryResult(apps: []);
}

class _Cleaner extends DiskCleanerService {
  _Cleaner(this.root)
    : super.forTesting(fullDiskScanSpawner: spawnFullDiskScan);

  final DiskTreeNode root;

  @override
  Stream<void> get driveChanges => const Stream<void>.empty();

  @override
  Future<List<DriveSpace>> getDriveSpace() async => [
    DriveSpace(
      path: root.fullPath,
      label: 'Test',
      totalBytes: 1000,
      freeBytes: 500,
    ),
  ];

  @override
  FullDiskScanResult? cachedFullScanResult(String drivePath) => null;

  @override
  Future<FullDiskScanHandle> scanFullDisk({
    required String drivePath,
    int maxDepth = 20,
    int minDisplayEntryBytes = defaultMinDisplayEntryBytes,
    int maxChildrenPerDirectory = defaultMaxChildrenPerDirectory,
  }) async => FullDiskScanHandle.completed(
    drivePath: drivePath,
    result: FullDiskScanResult(root: root, duration: Duration.zero),
  );
}

Widget _app(Widget child) => MaterialApp(
  locale: const Locale('en'),
  supportedLocales: const [Locale('en')],
  localizationsDelegates: const [
    AppLocalizationsDelegate(),
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  home: Scaffold(body: child),
);

/// Lets the real file reads finish until [finder] matches.
Future<void> _pumpUntilFound(WidgetTester tester, Finder finder) async {
  final elapsed = Stopwatch()..start();
  while (finder.evaluate().isEmpty) {
    if (elapsed.elapsed > const Duration(seconds: 10)) {
      fail('Never appeared: $finder');
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }
}

void main() {
  late Directory temp;

  setUp(() => temp = Directory.systemTemp.createTempSync('cb_modified_'));
  tearDown(() => temp.deleteSync(recursive: true));

  DiskTreeNode file(String name, DateTime modified, {int size = 100}) {
    final target = File(p.join(temp.path, name))
      ..writeAsStringSync('x')
      ..setLastModifiedSync(modified);
    return DiskTreeNode(
      name: name,
      fullPath: target.path,
      isFile: true,
      sizeBytes: size,
      fileCount: 1,
    );
  }

  for (final size in const [Size(1500, 1000), Size(900, 640)]) {
    testWidgets('the right pane shows last modified dates at $size', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(1500, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final root = DiskTreeNode(
        name: 'Test',
        fullPath: temp.path,
        sizeBytes: 350,
        fileCount: 5,
        newestFileModifiedMs: DateTime(2025, 1, 2, 12).millisecondsSinceEpoch,
        children: [
          DiskTreeNode(
            name: 'app',
            fullPath: (Directory(p.join(temp.path, 'app'))..createSync()).path,
            sizeBytes: 20,
            fileCount: 1,
            newestFileModifiedMs: DateTime(
              2025,
              1,
              2,
              12,
            ).millisecondsSinceEpoch,
          ),
          file('old.iso', DateTime(2019, 3, 4, 12), size: 200),
          file('new.iso', DateTime(2024, 11, 5, 12)),
          DiskTreeNode(
            name: '',
            fullPath: '',
            isFile: true,
            sizeBytes: 50,
            fileCount: 3,
            aggregatedItemCount: 3,
          ),
        ],
      );
      await tester.pumpWidget(
        _app(
          CbAgentCleanerScreen(
            cleanerService: _Cleaner(root),
            appInventoryService: _EmptyInventory(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('cleaner-utility-diskCleaner')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('cleaner-scan-cta')));
      await tester.pumpAndSettle();
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      for (final date in const ['2019-03-04', '2024-11-05']) {
        // Further rows of a short list are below its edge.
        await _pumpUntilFound(
          tester,
          find.text('Last modified: $date', skipOffstage: false),
        );
      }
      // A separate line, on folders only: the charted folder and 'app'.
      expect(
        find.text('Newest file inside: 2025-01-02', skipOffstage: false),
        findsNWidgets(2),
      );
      // The charted folder, 'app' and two files, not the roll-up row.
      expect(
        find.byType(CleanerModifiedDate, skipOffstage: false),
        findsNWidgets(4),
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('re-reads when the entries change, blank when missing', (
    tester,
  ) async {
    final node = file('a.bin', DateTime(2020, 1, 2, 12));
    Future<void> show(DiskTreeNode node) => tester.pumpWidget(
      _app(
        CleanerModifiedDate(
          node: node,
          formatDate: (date) => '${date.year}-${date.month}-${date.day}',
        ),
      ),
    );

    await show(node);
    await _pumpUntilFound(tester, find.text('Last modified: 2020-1-2'));

    // A refresh or cleanup keeps the node and replaces its children.
    File(node.fullPath).setLastModifiedSync(DateTime(2021, 5, 6, 12));
    node.replaceChildren([DiskTreeNode(name: 'b', fullPath: 'b')]);
    await show(node);
    await _pumpUntilFound(tester, find.text('Last modified: 2021-5-6'));

    await show(DiskTreeNode(name: 'gone', fullPath: p.join(temp.path, 'gone')));
    expect(find.text(''), findsOneWidget);
  });

  test('a missing path has no date', () async {
    expect(await readCleanerModifiedDate(p.join(temp.path, 'gone')), isNull);
  });

  test('a file Windows keeps open still has a date', () async {
    final listed = await Process.run('cmd', ['/c', 'dir', '/a', '/b', r'C:\']);
    final names = '${listed.stdout}'.split('\r\n');
    final name = [
      'pagefile.sys',
      'swapfile.sys',
      'hiberfil.sys',
    ].where(names.contains).firstOrNull;
    if (name == null) return markTestSkipped('No such file on C:');
    expect(
      (await readCleanerModifiedDate('C:\\$name'))!.isAfter(DateTime(2000)),
      isTrue,
    );
  }, skip: Platform.isWindows ? null : 'Windows only');
}
