import 'dart:async';

import 'package:cb_file_manager/bloc/cleaner_smart_clean/cleaner_smart_clean.dart';
import 'package:cb_file_manager/services/app_insights/app_insights_models.dart';
import 'package:cb_file_manager/services/disk_cleaner/cleaner_item_origin.dart';
import 'package:cb_file_manager/services/disk_cleaner/cleaner_models.dart';
import 'package:flutter_test/flutter_test.dart';

const String _local = r'C:\Users\me\AppData\Local';
const String _temp = '$_local\\Temp\\old.tmp';
const String _cache = '$_local\\Google\\Chrome\\User Data\\Default\\Cache\\f_1';
const String _bin = r'C:\$Recycle.Bin\S-1\$R1.txt';

final DateTime _now = DateTime(2026, 10, 26, 12);

JunkItem _item(String categoryId, String path, int size, {Duration? age}) =>
    JunkItem(
      path: path,
      sizeBytes: size,
      categoryId: categoryId,
      lastModified: _now.subtract(age ?? const Duration(days: 30)),
      isRecycleBinItem: categoryId == 'recycle_bin',
    );

ScanReport _report(Map<String, List<JunkItem>> items) => ScanReport(
  drivesScanned: const [r'C:\'],
  itemsByCategory: items,
  warnings: const [],
  scannedAt: _now,
);

CleanReport _cleanReport(List<String> succeeded) => CleanReport(
  freedBytes: 0,
  succeeded: succeeded,
  failed: const {},
  skippedUnsafe: const [],
  skippedInUse: const [],
  wasPermanent: false,
);

void main() {
  late List<List<JunkItem>> cleaned;

  CleanerSmartCleanCubit build({
    required Future<ScanReport> Function() scan,
    Future<CleanReport?> Function(List<JunkItem> items)? clean,
    void Function()? cancelScan,
  }) {
    cleaned = [];
    return CleanerSmartCleanCubit(
      scan: (_) => scan(),
      clean: (items, _) async {
        cleaned.add(items);
        return clean == null
            ? _cleanReport(items.map((i) => i.path).toList())
            : clean(items);
      },
      cancelScan: cancelScan,
      nowProvider: () => _now,
    );
  }

  test(
    'groups safe junk, largest first, with the Recycle Bin unchecked',
    () async {
      final cubit = build(
        scan: () async => _report({
          'windows_temp': [_item('windows_temp', _temp, 10)],
          'browser_cache': [_item('browser_cache', _cache, 500)],
          // Too new for quick clean.
          'app_cache': [
            _item(
              'app_cache',
              r'C:\Users\me\AppData\Roaming\discord\Cache\x',
              9,
              age: const Duration(hours: 1),
            ),
          ],
          'recycle_bin': [_item('recycle_bin', _bin, 7000)],
        }),
      );
      await cubit.scan();
      // Nothing starts checked.
      expect(cubit.state.selectedCount, 0);
      expect(cubit.state.allSelected, isFalse);
      expect(cubit.state.groupSelection('browser_cache'), isFalse);
      cubit.selectAll();

      final state = cubit.state;
      expect(state.status, CleanerSmartCleanStatus.ready);
      expect(state.groups.map((g) => g.categoryId), [
        'browser_cache',
        'windows_temp',
        'recycle_bin',
      ]);
      expect(state.groups.last.isPermanent, isTrue);
      expect(state.groupSelection('recycle_bin'), isFalse);
      expect(state.groupSelection('browser_cache'), isTrue);
      expect(state.selectedBytes, 510);
      expect(state.selectedCount, 2);
      expect(state.allSelected, isTrue);
      cubit.deselectAll();
      expect(cubit.state.selectedCount, 0);
      expect(cubit.state.groupSelection('recycle_bin'), isFalse);

      // Select all never unchecks a Recycle Bin the user checked.
      cubit.toggleGroup('recycle_bin');
      cubit.selectAll();
      expect(cubit.state.groupSelection('recycle_bin'), isTrue);
      expect(cubit.state.groupSelection('browser_cache'), isTrue);
      cubit.deselectAll();
      expect(cubit.state.groupSelection('recycle_bin'), isFalse);
      await cubit.close();
    },
  );

  test('toggles change the total and what clean receives', () async {
    final cubit = build(
      scan: () async => _report({
        'windows_temp': [_item('windows_temp', _temp, 10)],
        'browser_cache': [_item('browser_cache', _cache, 500)],
        'recycle_bin': [_item('recycle_bin', _bin, 7000)],
      }),
    );
    await cubit.scan();
    cubit.selectAll();
    cubit.toggleGroup('browser_cache');
    cubit.toggleGroup('recycle_bin');
    expect(cubit.state.selectedBytes, 7010);
    expect(cubit.state.selectedIncludesPermanent, isTrue);

    await cubit.clean();
    expect(cleaned.single.map((i) => i.path), unorderedEquals([_temp, _bin]));
    final result = cubit.state.result!;
    expect(cubit.state.status, CleanerSmartCleanStatus.ready);
    expect(cubit.state.groups.single.categoryId, 'browser_cache');
    expect(result.movedBytes, 10);
    expect(result.permanentBytes, 7000);
    expect(result.skippedCount, 0);
    await cubit.close();
  });

  test(
    'review-only downloads never enter cleanup and remain visible after cleaning',
    () async {
      const download = r'C:\Users\me\Downloads\old.zip';
      final cubit = build(
        scan: () async => _report({
          'windows_temp': [_item('windows_temp', _temp, 10)],
          'old_downloads_review': [
            _item(
              'old_downloads_review',
              download,
              999,
              age: const Duration(days: 100),
            ),
          ],
        }),
      );
      addTearDown(cubit.close);
      await cubit.scan();
      cubit.selectAll();
      expect(cubit.state.reviewCandidates.single.path, download);
      expect(cubit.state.selectedItems.map((item) => item.path), [_temp]);
      cubit.toggleGroup('old_downloads_review');
      expect(cubit.state.selectedBytes, 10);
      await cubit.clean();
      expect(cleaned.single.map((item) => item.path), [_temp]);
      expect(cubit.state.reviewCandidates.single.path, download);
    },
  );

  test('splits each group by app and kind, largest first', () async {
    const chrome = '$_local\\Google\\Chrome\\User Data\\Default';
    const edge = '$_local\\Microsoft\\Edge\\User Data\\Default';
    final cubit = build(
      scan: () async => _report({
        'browser_cache': [
          _item('browser_cache', _cache, 500),
          _item('browser_cache', '$chrome\\Cache\\f_2', 100),
          _item('browser_cache', '$chrome\\GPUCache\\data_1', 50),
          _item('browser_cache', '$edge\\Cache\\f_1', 300),
        ],
      }),
    );
    await cubit.scan();
    cubit.selectAll();
    final group = cubit.state.groups.single;
    expect(group.sources.map((s) => (s.origin.app, s.origin.kind, s.bytes)), [
      ('Google Chrome', CleanerItemKind.webCache, 600),
      ('Microsoft Edge', CleanerItemKind.webCache, 300),
      ('Google Chrome', CleanerItemKind.gpuCache, 50),
    ]);
    expect(group.topApps(), ['Google Chrome', 'Microsoft Edge']);
    await cubit.close();
  });

  test('a source can be left out on its own', () async {
    const edge = '$_local\\Microsoft\\Edge\\User Data\\Default\\Cache\\f_1';
    final cubit = build(
      scan: () async => _report({
        'browser_cache': [
          _item('browser_cache', _cache, 500),
          _item('browser_cache', edge, 300),
        ],
      }),
    );
    await cubit.scan();
    cubit.selectAll();
    final edgeKey = cubit.state.groups.single.sources
        .firstWhere((s) => s.origin.app == 'Microsoft Edge')
        .key;
    cubit.toggleSource('browser_cache', edgeKey);
    expect(cubit.state.groupSelection('browser_cache'), isNull);
    expect(cubit.state.selectedBytes, 500);

    // A partly checked group checks fully, then unchecks fully.
    cubit.toggleGroup('browser_cache');
    expect(cubit.state.groupSelection('browser_cache'), isTrue);
    cubit.toggleGroup('browser_cache');
    expect(cubit.state.groupSelection('browser_cache'), isFalse);
    expect(cubit.state.selectedCount, 0);

    cubit.toggleGroup('browser_cache');
    cubit.toggleSource('browser_cache', edgeKey);
    await cubit.clean();
    expect(cleaned.single.map((i) => i.path), [_cache]);
    expect(cubit.state.result!.movedBytes, 500);
    await cubit.close();
  });

  test('keeps every source, listing the largest and folding the rest', () {
    final items = [
      for (var i = 0; i < CleanerSmartCleanGroup.maxSources + 3; i++)
        _item('windows_temp', '$_local\\Temp\\Tool$i\\a.bin', 100 - i),
    ];
    final group = CleanerSmartCleanGroup(
      categoryId: 'windows_temp',
      items: items,
    );
    expect(group.sources, hasLength(items.length));
    expect(
      group.shownSources,
      hasLength(CleanerSmartCleanGroup.maxSources - 1),
    );
    expect(group.foldedSources, hasLength(4));
    expect(group.foldedSources.first.items.single.sizeBytes, 100 - 9);
    expect([
      ...group.shownSources,
      ...group.foldedSources,
    ], orderedEquals(group.sources));
  });

  test('a group with few sources folds none', () {
    final group = CleanerSmartCleanGroup(
      categoryId: 'windows_temp',
      items: [
        for (var i = 0; i < CleanerSmartCleanGroup.maxSources; i++)
          _item('windows_temp', '$_local\\Temp\\Tool$i\\a.bin', 100 - i),
      ],
    );
    expect(group.shownSources, hasLength(CleanerSmartCleanGroup.maxSources));
    expect(group.foldedSources, isEmpty);
  });

  group('folded sources', () {
    const count = CleanerSmartCleanGroup.maxSources + 3;
    String path(int i) => '$_local\\Temp\\Tool$i\\a.bin';

    Future<CleanerSmartCleanCubit> scanned() async {
      final cubit = build(
        scan: () async => _report({
          'windows_temp': [
            for (var i = 0; i < count; i++)
              _item('windows_temp', path(i), 100 - i),
          ],
        }),
      );
      await cubit.scan();
      cubit.selectAll();
      return cubit;
    }

    test('one folded source can be left out on its own', () async {
      final cubit = await scanned();
      final group = cubit.state.groups.single;
      final folded = group.foldedSources;
      final total = cubit.state.selectedBytes;

      cubit.toggleSource('windows_temp', folded[1].key);
      expect(
        cubit.state.sourcesSelection('windows_temp', group.foldedSources),
        isNull,
      );
      expect(cubit.state.groupSelection('windows_temp'), isNull);
      expect(cubit.state.selectedBytes, total - folded[1].bytes);

      await cubit.clean();
      expect(
        cleaned.single.map((i) => i.path),
        isNot(contains(folded[1].items.single.path)),
      );
      expect(cleaned.single, hasLength(count - 1));
      // Only the unchecked source is left, and it stays unchecked.
      final left = cubit.state.groups.single;
      expect(left.sources.single.key, folded[1].key);
      expect(left.foldedSources, isEmpty);
      expect(cubit.state.groupSelection('windows_temp'), isFalse);
      await cubit.close();
    });

    test(
      'the folded row checks and unchecks all its sources in one go',
      () async {
        final cubit = await scanned();
        final group = cubit.state.groups.single;
        final keys = group.foldedSources.map((s) => s.key).toList();
        final shownBytes = group.shownSources.fold<int>(
          0,
          (sum, s) => sum + s.bytes,
        );
        final states = <CleanerSmartCleanState>[];
        final sub = cubit.stream.listen(states.add);

        cubit.toggleSources('windows_temp', keys);
        await Future<void>.delayed(Duration.zero);
        expect(states, hasLength(1));
        expect(
          cubit.state.sourcesSelection('windows_temp', group.foldedSources),
          isFalse,
        );
        expect(cubit.state.selectedBytes, shownBytes);

        // Partly checked: the next toggle checks every folded source.
        cubit.toggleSource('windows_temp', keys.first);
        cubit.toggleSources('windows_temp', keys);
        expect(
          cubit.state.sourcesSelection('windows_temp', group.foldedSources),
          isTrue,
        );
        expect(cubit.state.groupSelection('windows_temp'), isTrue);
        await sub.cancel();
        await cubit.close();
      },
    );

    test('after a partial clean the rest are listed again', () async {
      final cubit = await scanned();
      final group = cubit.state.groups.single;
      // Clean only the listed sources.
      cubit.toggleSources(
        'windows_temp',
        group.foldedSources.map((s) => s.key),
      );
      await cubit.clean();
      final left = cubit.state.groups.single;
      expect(left.sources, hasLength(4));
      expect(left.foldedSources, isEmpty);
      expect(left.shownSources.map((s) => s.key), [
        for (final source in group.foldedSources) source.key,
      ]);
      expect(cubit.state.groupSelection('windows_temp'), isFalse);
      await cubit.close();
    });
  });

  group('installed apps', () {
    const warp = '$_local\\Temp\\Pkg\\.tmpv0.1-WarpSetup.exe';
    final warpApp = const InstalledAppInfo(
      id: 'warp',
      displayName: 'Warp',
      source: InstalledAppSource.win32,
    );

    Future<CleanerSmartCleanSource> scanWith(
      Future<List<InstalledAppInfo>> Function() apps, {
      Duration timeout = const Duration(seconds: 3),
    }) async {
      final cubit = CleanerSmartCleanCubit(
        scan: (_) async => _report({
          'windows_temp': [
            _item('windows_temp', '$_local\\Temp\\WarpSetup\\a.exe', 10),
            _item('windows_temp', warp, 20),
          ],
        }),
        clean: (_, _) async => null,
        nowProvider: () => _now,
        installedApps: apps,
        installedAppsTimeout: timeout,
      );
      await cubit.scan();
      cubit.selectAll();
      await cubit.close();
      return cubit.state.groups.single.sources.first;
    }

    test('name the files and merge one app into one source', () async {
      final source = await scanWith(() async => [warpApp]);
      expect(source.origin.app, 'Warp');
      expect(source.origin.installedApp?.id, 'warp');
      expect(source.items, hasLength(2));
    });

    test('a slow or failing inventory falls back to folder names', () async {
      for (final load in <Future<List<InstalledAppInfo>> Function()>[
        () => Completer<List<InstalledAppInfo>>().future,
        () async => throw StateError('registry'),
      ]) {
        final source = await scanWith(
          load,
          timeout: const Duration(milliseconds: 50),
        );
        expect(source.origin.installedApp, isNull);
      }
    });
  });

  test('counts items the clean left in place as skipped', () async {
    final cubit = build(
      scan: () async => _report({
        'windows_temp': [_item('windows_temp', _temp, 10)],
        'browser_cache': [_item('browser_cache', _cache, 500)],
      }),
      clean: (_) async => _cleanReport(const [_temp]),
    );
    await cubit.scan();
    cubit.selectAll();
    await cubit.clean();
    expect(cubit.state.result!.movedBytes, 10);
    expect(cubit.state.result!.skippedCount, 1);
    await cubit.close();
  });

  test('a clean that did not run keeps the results', () async {
    final cubit = build(
      scan: () async => _report({
        'windows_temp': [_item('windows_temp', _temp, 10)],
      }),
      clean: (_) async => null,
    );
    await cubit.scan();
    cubit.selectAll();
    await cubit.clean();
    expect(cubit.state.status, CleanerSmartCleanStatus.ready);
    expect(cubit.state.groups, hasLength(1));
    await cubit.close();
  });

  test(
    'accepts another selection while cleaning and excludes queued paths',
    () async {
      final first = Completer<CleanReport?>();
      final second = Completer<CleanReport?>();
      final cubit = build(
        scan: () async => _report({
          'windows_temp': [_item('windows_temp', _temp, 10)],
          'browser_cache': [_item('browser_cache', _cache, 500)],
        }),
        clean: (items) =>
            items.single.path == _temp ? first.future : second.future,
      );
      await cubit.scan();
      cubit.selectAll();
      cubit.toggleGroup('browser_cache');
      final firstRun = cubit.clean();
      expect(cubit.state.selectedCount, 0);
      cubit.toggleGroup('browser_cache');
      expect(cubit.state.selectedItems.single.path, _cache);
      final secondRun = cubit.clean();
      await cubit.clean();
      expect(cleaned, hasLength(2));
      expect(cubit.state.pendingPaths, {_temp, _cache});
      first.complete(_cleanReport([_temp]));
      await firstRun;
      expect(cubit.state.status, CleanerSmartCleanStatus.cleaning);
      expect(cubit.state.groups.single.categoryId, 'browser_cache');
      expect(cubit.state.selectedCount, 0);
      second.complete(_cleanReport([_cache]));
      await secondRun;
      expect(cubit.state.status, CleanerSmartCleanStatus.ready);
      expect(cubit.state.groups, isEmpty);
      expect(cubit.state.pendingPaths, isEmpty);
      await cubit.close();
    },
  );

  test('progress ticks reuse the selection; POSIX folders hide children', () {
    const dir = '/Users/me/Library/Caches/com.app';
    final group = CleanerSmartCleanGroup(
      categoryId: 'app_cache',
      items: [
        _item('app_cache', '$dir/a', 3),
        _item('app_cache', '$dir/sub/b', 4),
        _item('app_cache', '/Users/me/Library/Caches/com.app2/c', 5),
      ],
    );
    final cleaning = CleanerSmartCleanState(
      status: CleanerSmartCleanStatus.cleaning,
      groups: [group],
      pendingPaths: const {dir},
    );
    expect(cleaning.selectedCount, 1);
    expect(cleaning.selectedBytes, 5);
    final tick = cleaning.copyWith(cleanDone: 1, cleanTotal: 2);
    expect(
      identical(tick.selectedSources(group), cleaning.selectedSources(group)),
      isTrue,
    );
    final unchecked = tick.copyWith(
      excluded: {
        for (final source in group.sources)
          CleanerSmartCleanState.sourceId('app_cache', source.key),
      },
    );
    expect(unchecked.selectedCount, 0);
    expect(tick.selectedCount, 1);
  });

  test(
    'failed items stay available and newer selection changes survive',
    () async {
      final pending = Completer<CleanReport?>();
      final cubit = build(
        scan: () async => _report({
          'windows_temp': [_item('windows_temp', _temp, 10)],
          'browser_cache': [_item('browser_cache', _cache, 500)],
        }),
        clean: (_) => pending.future,
      );
      await cubit.scan();
      cubit.selectAll();
      cubit.toggleGroup('browser_cache');
      final run = cubit.clean();
      cubit.toggleGroup('browser_cache');
      pending.complete(null);
      await run;
      expect(
        cubit.state.selectedItems.map((item) => item.path),
        unorderedEquals([_temp, _cache]),
      );
      expect(cubit.state.pendingPaths, isEmpty);
      await cubit.close();
    },
  );

  test('a busy scanner becomes a failure, not a crash', () async {
    final cubit = build(scan: () async => throw CleanerScanBusyError());
    await cubit.scan();
    cubit.selectAll();
    expect(cubit.state.status, CleanerSmartCleanStatus.failure);
    expect(cubit.state.error, CleanerSmartCleanError.busy);
    await cubit.close();
  });

  test('cancel drops the scan result that arrives afterwards', () async {
    final pending = Completer<ScanReport>();
    var cancelled = false;
    final cubit = build(
      scan: () => pending.future,
      cancelScan: () => cancelled = true,
    );
    final scan = cubit.scan();
    expect(cubit.state.status, CleanerSmartCleanStatus.scanning);
    cubit.cancelScan();
    pending.complete(
      _report({
        'windows_temp': [_item('windows_temp', _temp, 10)],
      }),
    );
    await scan;
    expect(cancelled, isTrue);
    expect(cubit.state.status, CleanerSmartCleanStatus.idle);
    expect(cubit.state.groups, isEmpty);
    await cubit.close();
  });
}
