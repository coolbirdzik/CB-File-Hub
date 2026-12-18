import 'dart:async';

import 'package:cb_file_manager/config/languages/app_localizations_delegate.dart';
import 'package:cb_file_manager/services/app_insights/app_insights_models.dart';
import 'package:cb_file_manager/services/app_insights/windows_app_inventory_service.dart';
import 'package:cb_file_manager/services/disk_cleaner/cleaner_models.dart';
import 'package:cb_file_manager/services/disk_cleaner/disk_cleaner_service.dart';
import 'package:cb_file_manager/services/disk_cleaner/disk_tree_node.dart';
import 'package:cb_file_manager/services/disk_cleaner/full_disk_scan_isolate.dart';
import 'package:cb_file_manager/ui/screens/cb_agent_cleaner/cb_agent_cleaner_screen.dart';
import 'package:cb_file_manager/ui/screens/cb_agent_cleaner/cleaner_dashboard.dart';
import 'package:cb_file_manager/ui/screens/cb_agent_cleaner/cleaner_progress_widgets.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalMaterialLocalizations, GlobalCupertinoLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _gb = 1024 * 1024 * 1024;

class _EmptyInventory extends WindowsAppInventoryService {
  @override
  Future<InstalledAppInventoryResult> loadInventory({
    void Function(InstalledAppInventoryResult)? onSnapshot,
  }) async => const InstalledAppInventoryResult(apps: []);
}

class _ObservedFolder extends DiskTreeNode {
  _ObservedFolder()
    : super(
        name: 'Keep',
        fullPath: r'C:\Archive\Keep',
        sizeBytes: _gb,
        fileCount: 1,
        children: [
          DiskTreeNode(
            name: 'keep.mkv',
            fullPath: r'C:\Archive\Keep\keep.mkv',
            isFile: true,
            sizeBytes: _gb,
            fileCount: 1,
          ),
        ],
      );

  int childrenReads = 0;

  @override
  List<DiskTreeNode> get children {
    childrenReads++;
    return super.children;
  }
}

class _Cleaner extends DiskCleanerService {
  _Cleaner() : super.forTesting(fullDiskScanSpawner: spawnFullDiskScan);

  final removed = DiskTreeNode(
    name: 'remove.iso',
    fullPath: r'C:\remove.iso',
    isFile: true,
    sizeBytes: 2 * _gb,
    fileCount: 1,
  );
  final kept = _ObservedFolder();
  late final root = DiskTreeNode(
    name: r'C:\',
    fullPath: r'C:\',
    sizeBytes: 3 * _gb,
    fileCount: 2,
    isExpanded: true,
    children: [
      removed,
      DiskTreeNode(
        name: 'Archive',
        fullPath: r'C:\Archive',
        sizeBytes: _gb,
        fileCount: 1,
        children: [kept],
      ),
    ],
  );
  int scans = 0;
  final requests = <({List<JunkItem> items, bool permanent})>[];
  bool failDelete = false;
  bool requiresAdmin = false;
  final failureActions = <CleanFailureAction>[];
  final holds = <Completer<void>>[];
  int? throwOnRequest;
  bool reportPreparation = false;
  bool reportFolderBytes = false;
  var reportShellCounting = false;

  // The real getter listens to a macOS platform channel on Mac hosts.
  @override
  Stream<void> get driveChanges => const Stream<void>.empty();

  @override
  Future<List<DriveSpace>> getDriveSpace() async => const [
    DriveSpace(
      path: r'C:\',
      label: 'Test',
      totalBytes: 10 * _gb,
      freeBytes: 7 * _gb,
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
  }) async {
    scans++;
    return FullDiskScanHandle.completed(
      drivePath: drivePath,
      result: FullDiskScanResult(root: root, duration: Duration.zero),
    );
  }

  @override
  Future<CleanReport> cleanJunk({
    required List<JunkItem> items,
    required bool permanent,
    void Function(int done, int total, String? currentPath)? onProgress,
    void Function(int doneBytes, int totalBytes)? onBytesProgress,
    void Function(double? fraction, int counted)? onShellProgress,
    Future<CleanFailureAction> Function(CleanFailureDetails details)?
    onDeleteFailure,
  }) async {
    requests.add((items: items, permanent: permanent));
    final index = requests.length - 1;
    if (reportPreparation) onProgress?.call(1234, 0, r'C:\cache\reading');
    if (reportFolderBytes) {
      // One of two targets is a folder still being deleted.
      onBytesProgress?.call(50, 200);
      onProgress?.call(0, 2, r'C:\remove.iso\inner.bin');
    }
    if (reportShellCounting) {
      // The Recycle Bin is still counting the folder: nothing has moved yet.
      onShellProgress?.call(0.2, 1234);
      onBytesProgress?.call(0, 200);
      onProgress?.call(0, 2, null);
    }
    if (index < holds.length) await holds[index].future;
    if (throwOnRequest == index) throw StateError('Test cleanup failed');
    if (failDelete && onDeleteFailure != null) {
      failureActions.add(
        await onDeleteFailure(
          CleanFailureDetails(
            item: items.first,
            reason: 'Delete failed',
            isInUse: false,
            blockedPath: null,
            permanent: permanent,
            canRetryAsAdministrator: requiresAdmin,
          ),
        ),
      );
    }
    return CleanReport(
      freedBytes: items.fold(0, (sum, item) => sum + item.sizeBytes),
      succeeded: items.map((item) => item.path).toList(),
      failed: const {},
      skippedUnsafe: const [],
      skippedInUse: const [],
      wasPermanent: permanent,
    );
  }
}

Future<void> _pumpCleaner(
  WidgetTester tester,
  _Cleaner cleaner, {
  String languageCode = 'en',
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(1500, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      locale: Locale(languageCode),
      supportedLocales: const [Locale('en'), Locale('vi')],
      localizationsDelegates: const [
        AppLocalizationsDelegate(),
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Scaffold(
        body: CbAgentCleanerScreen(
          cleanerService: cleaner,
          appInventoryService: _EmptyInventory(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await _openDiskUsage(tester);
  await tester.tap(find.byKey(const ValueKey('cleaner-scan-cta')));
  await tester.pumpAndSettle();
}

Future<void> _select(WidgetTester tester) async {
  await tester.tap(
    find.byKey(const ValueKey(r'cleaner-tree-row-idle-C:\remove.iso')),
  );
  await tester.pumpAndSettle();
}

Future<void> _finishCleanup(WidgetTester tester) async {
  await tester.pump();
  final deadline = Stopwatch()..start();
  // Dashboard diagnosis now runs in a real isolate; allow its port messages
  // to arrive while pumping the progress UI under the widget test clock.
  while (find
      .byKey(const ValueKey('cleaner-cleaning-progress'))
      .evaluate()
      .isNotEmpty) {
    if (deadline.elapsed > const Duration(seconds: 10)) {
      fail('Cleanup did not finish');
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 16));
  }
  await tester.pumpAndSettle();
}

void main() {
  for (final languageCode in ['en', 'vi']) {
    testWidgets(
      'system files stay visible and cannot be deleted ($languageCode)',
      (tester) async {
        final cleaner = _Cleaner();
        final pagefile = DiskTreeNode(
          name: 'pagefile.sys',
          fullPath: r'C:\pagefile.sys',
          isFile: true,
          sizeBytes: _gb,
        );
        final cache = DiskTreeNode(
          name: 'cache.tmp',
          fullPath: r'C:\Windows\Temp\cache.tmp',
          isFile: true,
          sizeBytes: 1024,
          junkCategoryId: 'windows_temp',
        );
        final windows = DiskTreeNode(
          name: 'Windows',
          fullPath: r'C:\Windows',
          sizeBytes: _gb,
          isExpanded: true,
          children: [cache],
        );
        cleaner.root.replaceChildren([pagefile, windows]);
        await _pumpCleaner(tester, cleaner, languageCode: languageCode);
        for (final node in [pagefile, windows]) {
          final badge = find.byKey(
            ValueKey('cleaner-protected-${node.fullPath}'),
          );
          expect(badge, findsOneWidget);
          expect(
            find.descendant(
              of: badge,
              matching: find.text(
                languageCode == 'vi' ? 'Không được xoá' : 'Cannot delete',
              ),
            ),
            findsOneWidget,
          );
          await tester.tap(
            find.byKey(ValueKey('cleaner-tree-row-idle-${node.fullPath}')),
          );
          await tester.pumpAndSettle();
          await tester.sendKeyEvent(LogicalKeyboardKey.space);
          await tester.sendKeyEvent(LogicalKeyboardKey.delete);
          await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
          await tester.sendKeyEvent(LogicalKeyboardKey.delete);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
          await tester.pumpAndSettle();
          expect(find.byType(AlertDialog), findsNothing);
          expect(node.isSelectedForDeletion, isFalse);
        }
        expect(cleaner.requests, isEmpty);
        if (!windows.isExpanded) {
          await tester.tap(
            find
                .descendant(
                  of: find.byKey(
                    ValueKey('cleaner-tree-row-idle-${windows.fullPath}'),
                  ),
                  matching: find.byType(Icon),
                )
                .first,
          );
          await tester.pumpAndSettle();
        }
        expect(
          find.byKey(ValueKey('cleaner-protected-${cache.fullPath}')),
          findsNothing,
        );
        await tester.tap(
          find.byKey(ValueKey('cleaner-tree-row-idle-${cache.fullPath}')),
        );
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.delete);
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
      },
    );
  }

  group('Shift+arrow range selection', () {
    DiskTreeNode file(String path) => DiskTreeNode(
      name: path.split(r'\').last,
      fullPath: path,
      isFile: true,
      sizeBytes: _gb,
      fileCount: 1,
    );

    Future<void> press(
      WidgetTester tester,
      LogicalKeyboardKey key, {
      bool shift = false,
    }) async {
      if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(key);
      if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
    }

    Future<void> tapRow(WidgetTester tester, String path) async {
      await tester.tap(find.byKey(ValueKey('cleaner-tree-row-idle-$path')));
      await tester.pumpAndSettle();
    }

    Set<String> selected(List<DiskTreeNode> nodes) => {
      for (final node in nodes)
        if (node.isSelectedForDeletion) node.name,
    };

    testWidgets('grows, shrinks and flips around the clicked row', (
      tester,
    ) async {
      final cleaner = _Cleaner();
      final files = [
        for (final name in ['a', 'b', 'c', 'd', 'e']) file('C:\\$name.iso'),
      ];
      cleaner.root.replaceChildren(files);
      await _pumpCleaner(tester, cleaner);
      await tapRow(tester, r'C:\c.iso');

      await press(tester, LogicalKeyboardKey.arrowDown, shift: true);
      await press(tester, LogicalKeyboardKey.arrowDown, shift: true);
      expect(selected(files), {'c.iso', 'd.iso', 'e.iso'});
      for (final name in ['c', 'd', 'e']) {
        expect(
          find.byKey(ValueKey('cleaner-tree-row-selected-C:\\$name.iso')),
          findsOneWidget,
        );
      }

      await press(tester, LogicalKeyboardKey.arrowUp, shift: true);
      expect(selected(files), {'c.iso', 'd.iso'});

      await press(tester, LogicalKeyboardKey.home, shift: true);
      expect(selected(files), {'a.iso', 'b.iso', 'c.iso'});
      await press(tester, LogicalKeyboardKey.end, shift: true);
      expect(selected(files), {'c.iso', 'd.iso', 'e.iso'});

      // A plain arrow only moves the focus, and the next range starts there.
      await press(tester, LogicalKeyboardKey.arrowUp);
      expect(selected(files), {'c.iso', 'd.iso', 'e.iso'});
      await press(tester, LogicalKeyboardKey.arrowUp, shift: true);
      expect(selected(files), {'c.iso', 'd.iso'});
    });

    testWidgets('holding the arrow keeps extending', (tester) async {
      final cleaner = _Cleaner();
      final files = [
        for (final name in ['a', 'b', 'c', 'd']) file('C:\\$name.iso'),
      ];
      cleaner.root.replaceChildren(files);
      await _pumpCleaner(tester, cleaner);
      await tapRow(tester, r'C:\a.iso');

      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(selected(files), {'a.iso', 'b.iso', 'c.iso', 'd.iso'});
    });

    testWidgets('steps over roll-up rows and skips protected files', (
      tester,
    ) async {
      final cleaner = _Cleaner();
      final rows = [
        file(r'C:\a.iso'),
        DiskTreeNode(
          name: '',
          fullPath: '',
          isFile: true,
          sizeBytes: 10,
          aggregatedItemCount: 3,
        ),
        file(r'C:\pagefile.sys'),
        file(r'C:\b.iso'),
      ];
      cleaner.root.replaceChildren(rows);
      await _pumpCleaner(tester, cleaner);
      await tapRow(tester, r'C:\a.iso');

      await press(tester, LogicalKeyboardKey.arrowDown, shift: true);
      await press(tester, LogicalKeyboardKey.arrowDown, shift: true);
      expect(selected(rows), {'a.iso', 'b.iso'});
    });

    testWidgets('tints the rows inside a selected folder', (tester) async {
      final cleaner = _Cleaner();
      final child = file(r'C:\Folder\child.iso');
      final folder = DiskTreeNode(
        name: 'Folder',
        fullPath: r'C:\Folder',
        sizeBytes: _gb,
        fileCount: 1,
        children: [child],
      );
      final after = file(r'C:\after.iso');
      cleaner.root.replaceChildren([folder, after]);
      await _pumpCleaner(tester, cleaner);
      await tapRow(tester, r'C:\Folder');
      // Results open collapsed; the right arrow shows the child.
      await press(tester, LogicalKeyboardKey.arrowRight);
      await press(tester, LogicalKeyboardKey.arrowDown, shift: true);
      await press(tester, LogicalKeyboardKey.arrowDown, shift: true);

      // The folder already covers its child, so only two targets exist.
      expect(selected([folder, child, after]), {'Folder', 'after.iso'});
      Color? tint(String state, String path) {
        final row = tester.widget<AnimatedContainer>(
          find.byKey(ValueKey('cleaner-tree-row-$state-$path')),
        );
        return (row.decoration! as BoxDecoration).color;
      }

      final covered = tint('idle', r'C:\Folder\child.iso')!;
      final target = tint('selected', r'C:\Folder')!;
      expect(covered.withValues(alpha: 1), target.withValues(alpha: 1));
      expect(covered.a, inExclusiveRange(0.06, target.a));
    });
  });

  for (final requiresAdmin in [true, false]) {
    testWidgets(
      'delete failure offers the appropriate retry (admin: $requiresAdmin)',
      (tester) async {
        final cleaner = _Cleaner()
          ..failDelete = true
          ..requiresAdmin = requiresAdmin;
        await _pumpCleaner(tester, cleaner);
        await _select(tester);
        await tester.sendKeyEvent(LogicalKeyboardKey.delete);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        for (var i = 0; i < 10 && cleaner.requests.isEmpty; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        await tester.pump();
        final retry = find.widgetWithText(
          FilledButton,
          requiresAdmin ? 'Retry (Admin Access)' : 'Try again',
        );
        expect(retry, findsOneWidget);
        expect(cleaner.failureActions, isEmpty);
        if (requiresAdmin) {
          expect(
            find.textContaining('Administrator privileges required'),
            findsOneWidget,
          );
        }
        await tester.tap(retry);
        await _finishCleanup(tester);
        expect(cleaner.failureActions, [
          requiresAdmin
              ? CleanFailureAction.retryAsAdministrator
              : CleanFailureAction.retry,
        ]);
      },
    );
  }

  for (final permanent in [false, true]) {
    testWidgets('macOS ${permanent ? '⌥⌘⌫' : '⌘⌫'} deletes the selection '
        '(permanent: $permanent)', (tester) async {
      final cleaner = _Cleaner();
      await _pumpCleaner(tester, cleaner);
      await _select(tester);

      // A Mac's ⌫ key is backspace; plain ⌫ alone must not delete.
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      if (permanent) {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      if (permanent) {
        await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      }
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _finishCleanup(tester);

      expect(cleaner.requests, hasLength(1));
      expect(cleaner.requests.single.permanent, permanent);
      expect(cleaner.requests.single.items.single.path, r'C:\remove.iso');
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
  }

  testWidgets('macOS ⇧⌫ permanently deletes like Windows Shift+Delete', (
    tester,
  ) async {
    final cleaner = _Cleaner();
    await _pumpCleaner(tester, cleaner);
    await _select(tester);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _finishCleanup(tester);

    expect(cleaner.requests, hasLength(1));
    expect(cleaner.requests.single.permanent, isTrue);
    expect(cleaner.requests.single.items.single.path, r'C:\remove.iso');
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  for (final permanent in [false, true]) {
    testWidgets('Enter confirms selected deletion (permanent: $permanent)', (
      tester,
    ) async {
      final cleaner = _Cleaner();
      await _pumpCleaner(tester, cleaner);
      await _select(tester);

      Future<void> openDialog() async {
        if (permanent) {
          await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        }
        await tester.sendKeyEvent(LogicalKeyboardKey.delete);
        if (permanent) {
          await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        }
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);
      }

      await openDialog();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(cleaner.requests, isEmpty);
      expect(cleaner.root.children, contains(cleaner.removed));

      await tester.tap(
        find.byKey(const ValueKey(r'cleaner-tree-row-selected-C:\remove.iso')),
      );
      await openDialog();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _finishCleanup(tester);

      expect(find.byType(AlertDialog), findsNothing);
      expect(cleaner.requests, hasLength(1));
      expect(cleaner.requests.single.permanent, permanent);
      expect(
        cleaner.requests.single.items.single.path,
        cleaner.removed.fullPath,
      );
      expect(cleaner.root.children.map((node) => node.name), ['Archive']);
      expect(cleaner.root.sizeBytes, _gb);
      expect(cleaner.scans, 1);
    });
  }

  testWidgets(
    'cleanup keeps results and dashboard visible without a success screen',
    (tester) async {
      final cleaner = _Cleaner();
      await _pumpCleaner(tester, cleaner);
      await tester.tap(
        find.byKey(const ValueKey('cleaner-dashboard-card-largeFiles')),
      );
      await tester.pumpAndSettle();
      final dashboard = tester.state(find.byType(CleanerDashboard));
      final results = tester.element(find.byKey(const ValueKey('results')));

      await _select(tester);
      await tester.tap(find.byKey(const ValueKey('cleaner-review-and-clean')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('cleaner-confirm-clean')));
      await _finishCleanup(tester);
      expect(cleaner.requests, hasLength(1));
      expect(
        find.byKey(const ValueKey('cleaner-continue-results')),
        findsNothing,
      );
      expect(find.byType(CleanerDashboard), findsOneWidget);
      expect(
        tester.state(find.byType(CleanerDashboard, skipOffstage: false)),
        same(dashboard),
      );

      cleaner.kept.childrenReads = 0;
      await tester.pumpAndSettle();
      expect(
        cleaner.kept.childrenReads,
        0,
        reason: 'Continue must not traverse the unchanged collapsed subtree',
      );
      expect(tester.state(find.byType(CleanerDashboard)), same(dashboard));
      expect(
        tester.element(find.byKey(const ValueKey('results'))),
        same(results),
      );
      expect(
        find.byKey(const ValueKey('cleaner-dashboard-detail-largeFiles')),
        findsOneWidget,
      );
      expect(find.text('remove.iso'), findsNothing);
      expect(find.text('keep.mkv'), findsWidgets);
      expect(cleaner.root.sizeBytes, _gb);
      expect(cleaner.root.fileCount, 1);
      expect(cleaner.scans, 1);
    },
  );

  testWidgets('the bar follows removed bytes inside a folder being deleted', (
    tester,
  ) async {
    final cleaner = _Cleaner()..reportFolderBytes = true;
    final hold = Completer<void>();
    cleaner.holds.add(hold);
    await _pumpCleaner(tester, cleaner);
    await _select(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final progress = find.byKey(const ValueKey('cleaner-cleaning-progress'));
    // The indicator animates toward this target value.
    final bar = find.descendant(
      of: progress,
      matching: find.byType(CleanerProgressBar),
    );
    // 50 of 200 bytes, although no target has finished (0 / 2).
    expect(tester.widget<CleanerProgressBar>(bar).value, 0.25);
    expect(
      find.descendant(of: progress, matching: find.text('25%')),
      findsOneWidget,
    );
    expect(find.textContaining(r'C:\remove.iso\inner.bin'), findsOneWidget);
    hold.complete();
    await _finishCleanup(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('recycling one large folder shows live counts and a moving bar', (
    tester,
  ) async {
    final cleaner = _Cleaner()..reportShellCounting = true;
    final hold = Completer<void>();
    cleaner.holds.add(hold);
    await _pumpCleaner(tester, cleaner);
    await _select(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final progress = find.byKey(const ValueKey('cleaner-cleaning-progress'));
    final bar = find.descendant(
      of: progress,
      matching: find.byType(CleanerProgressBar),
    );
    expect(tester.widget<CleanerProgressBar>(bar).value, 0.2);
    expect(
      find.descendant(
        of: progress,
        matching: find.text('Preparing files · 1234 found'),
      ),
      findsOneWidget,
    );
    hold.complete();
    await tester.pump();
    // The deleted folder still has to leave the results tree.
    expect(
      find.descendant(of: progress, matching: find.text('Updating results...')),
      findsOneWidget,
    );
    expect(tester.widget<CleanerProgressBar>(bar).value, isNull);
    await _finishCleanup(tester);
    expect(tester.takeException(), isNull);
  });

  for (final language in ['en', 'vi']) {
    testWidgets(
      'preparing files shows discovered count without a false remaining total ($language)',
      (tester) async {
        final cleaner = _Cleaner()..reportPreparation = true;
        final hold = Completer<void>();
        cleaner.holds.add(hold);
        await _pumpCleaner(tester, cleaner, languageCode: language);
        await _select(tester);
        await tester.sendKeyEvent(LogicalKeyboardKey.delete);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(
          find.text(
            language == 'vi'
                ? 'Đang chuẩn bị · đã tìm thấy 1234 mục'
                : 'Preparing files · 1234 found',
          ),
          findsOneWidget,
        );
        final progress = find.byKey(
          const ValueKey('cleaner-cleaning-progress'),
        );
        final bar = find.descendant(
          of: progress,
          matching: find.byType(LinearProgressIndicator),
        );
        expect(tester.widget<LinearProgressIndicator>(bar).value, isNull);
        expect(find.textContaining('-1234'), findsNothing);
        expect(find.textContaining(r'C:\cache\reading'), findsOneWidget);
        hold.complete();
        await _finishCleanup(tester);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final failFirst in [false, true]) {
    testWidgets(
      'Delete queues distinct batches and continues after failure: $failFirst',
      (tester) async {
        final cleaner = _Cleaner();
        final second = DiskTreeNode(
          name: 'second.iso',
          fullPath: r'C:\second.iso',
          isFile: true,
          sizeBytes: _gb,
          fileCount: 1,
        );
        cleaner.root.replaceChildren([...cleaner.root.children, second]);
        final firstHold = Completer<void>();
        final secondHold = Completer<void>();
        cleaner.holds.addAll([firstHold, secondHold]);
        if (failFirst) cleaner.throwOnRequest = 0;
        await _pumpCleaner(tester, cleaner);

        Future<void> queue(String path, {bool permanent = false}) async {
          await tester.tap(find.byKey(ValueKey('cleaner-tree-row-idle-$path')));
          await tester.pump(const Duration(milliseconds: 300));
          if (permanent) {
            await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
          }
          await tester.sendKeyEvent(LogicalKeyboardKey.delete);
          if (permanent) {
            await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
          }
          await tester.pump(const Duration(milliseconds: 300));
          expect(find.byType(AlertDialog), findsOneWidget);
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
        }

        await queue(cleaner.removed.fullPath);
        expect(cleaner.requests, hasLength(1));
        await queue(second.fullPath, permanent: true);
        expect(
          cleaner.requests,
          hasLength(1),
          reason: 'Only one service cleanup runs at a time',
        );
        expect(find.text('1 cleanup(s) queued'), findsOneWidget);
        // Repeated Delete on the same reserved target cannot add another batch.
        await queue(second.fullPath);
        expect(cleaner.requests, hasLength(1));
        expect(find.text('1 cleanup(s) queued'), findsOneWidget);

        // A fresh selection made while deleting must survive completion.
        final archive = find.byKey(
          const ValueKey(r'cleaner-tree-row-idle-C:\Archive'),
        );
        await tester.tap(archive);
        await tester.pump();
        firstHold.complete();
        final deadline = Stopwatch()..start();
        while (cleaner.requests.length < 2) {
          if (deadline.elapsed > const Duration(seconds: 10)) {
            fail('Second cleanup did not start');
          }
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(cleaner.requests[0].permanent, isFalse);
        expect(cleaner.requests[1].permanent, isTrue);
        expect(cleaner.requests[1].items.single.path, second.fullPath);
        expect(
          find.byKey(const ValueKey(r'cleaner-tree-row-selected-C:\Archive')),
          findsOneWidget,
        );
        secondHold.complete();
        await _finishCleanup(tester);
        expect(cleaner.requests, hasLength(2));
        expect(
          find.byKey(const ValueKey('cleaner-continue-results')),
          findsNothing,
        );
        expect(find.text('second.iso'), findsNothing);
        expect(
          find.text('remove.iso'),
          failFirst ? findsWidgets : findsNothing,
        );
        expect(cleaner.scans, 1);
        expect(tester.takeException(), isNull);
      },
    );
  }
}

/// The Cleaner opens on Smart Clean; these tests drive Disk usage.
Future<void> _openDiskUsage(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('cleaner-utility-diskCleaner')));
  await tester.pumpAndSettle();
}
