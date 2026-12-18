import 'dart:io';

import 'package:cb_file_manager/services/disk_cleaner/disk_tree_node.dart';
import 'package:cb_file_manager/services/disk_cleaner/full_disk_scan_isolate.dart';
import 'package:cb_native/cb_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// The Disk Cleaner walks with package:cb_native when it is built. Its result
/// must be the one the Dart walker produces: same nodes, sizes, junk, folded
/// rows, coverage issues and old-large evidence.
void main() {
  final skip = !Platform.isWindows
      ? 'the full-disk scanner is Windows-only'
      : !CbNative.isAvailable
      ? 'Rust library not built'
      : null;

  late Directory root;

  setUpAll(() async {
    if (skip != null) return;
    root = await Directory.systemTemp.createTemp('cb_native_disk_scan_');
    Future<void> file(String relative, int size) async {
      final target = File(p.join(root.path, relative));
      await target.parent.create(recursive: true);
      final handle = await target.open(mode: FileMode.write);
      await handle.truncate(size);
      await handle.close();
    }

    for (var i = 0; i < 8; i++) {
      await file('media/clip_$i.mp4', 1000 + i * 100);
    }
    await file('media/tiny.txt', 3);
    await file('media/Bổ Não/nested.mkv', 4096);
    await file('media/huge.iso', 101 * 1024 * 1024);
    // Old-large evidence needs a file untouched for months.
    final huge = File(p.join(root.path, 'media', 'huge.iso'));
    await huge.setLastModified(DateTime(2020));
    await huge.setLastAccessed(DateTime(2020));
    await file('cache/a.bin', 2048);
    await file('cache/deep/b.bin', 512);
    await file('work/build.tmp', 700);
    await file('work/keep.doc', 900);
    await file('work/THUMBS1.DB', 50);
    await file('a/b/c/d/e/too_deep.txt', 10);
    await Directory(p.join(root.path, r'$RECYCLE.BIN')).create();
    await file(r'$RECYCLE.BIN/ignored.bin', 5000);
    final junction = await Process.run('cmd', [
      '/c',
      'mklink',
      '/J',
      p.join(root.path, 'link_to_media'),
      p.join(root.path, 'media'),
    ]);
    expect(junction.exitCode, 0, reason: '${junction.stderr}');
  });

  tearDownAll(() async {
    if (skip != null) return;
    await root.delete(recursive: true);
  });

  List<FullDiskJunkRule> rules() => [
    FullDiskJunkRule(basePath: p.join(root.path, 'cache'), categoryId: 'cache'),
    FullDiskJunkRule(
      basePath: p.join(root.path, 'work'),
      categoryId: 'temp',
      includeGlobs: const ['*.tmp', 'thumbs?.db'],
    ),
  ];

  Future<FullDiskScanResult> scan({
    required bool native,
    DiskTreeNode? baseRoot,
    List<String> dirty = const [],
  }) async {
    final handle = await spawnFullDiskScan(
      drivePath: root.path,
      maxDepth: 4,
      minDisplayEntryBytes: 600,
      maxChildrenPerDirectory: 3,
      junkRules: rules(),
      baseRoot: baseRoot,
      trackedDirtyDirectories: dirty,
      hasTrackedChanges: baseRoot != null,
      useNativeScanner: native,
    );
    handle.progress.listen((_) {});
    handle.treeSnapshots.listen((_) {});
    return handle.future;
  }

  test('full scan matches the Dart walker', () async {
    final dart = await scan(native: false);
    final native = await scan(native: true);
    _expectSameResult(native, dart);

    expect(dart.root.junkBytes, greaterThan(0));
    expect(
      dart.coverageIssues.map((issue) => issue.reason),
      containsAll([
        FullDiskScanCoverageIssueReason.reparsePoint,
        FullDiskScanCoverageIssueReason.maxDepthReached,
      ]),
    );
    expect(dart.oldLargeItems.map((item) => item.name), contains('huge.iso'));
  }, skip: skip);

  test(
    'old folders are judged by their newest content, outermost only',
    () async {
      final tree = await Directory.systemTemp.createTemp('cb_old_activity_');
      addTearDown(() => tree.delete(recursive: true));
      Future<File> sparse(String relative, int size, DateTime time) async {
        final target = File(p.join(tree.path, relative));
        await target.parent.create(recursive: true);
        await target.create();
        // Sparse, so a 300 MB fixture takes no disk space.
        await Process.run('fsutil', ['sparse', 'setflag', target.path]);
        final handle = await target.open(mode: FileMode.append);
        await handle.truncate(size);
        await handle.close();
        await target.setLastModified(time);
        await target.setLastAccessed(time);
        return target;
      }

      const mb = 1024 * 1024;
      final old = DateTime(2019);
      // AppData-like: the folders themselves look years old, but a file deep
      // inside was used today.
      await sparse('appdata/local/old.bin', 400 * mb, old);
      await sparse('appdata/local/cache.bin', 300 * mb, DateTime.now());
      // Untouched for years as a whole.
      await sparse('archive/old1.bin', 300 * mb, old);
      await sparse('archive/sub/old2.bin', 300 * mb, old);
      // Directory times last: creating entries refreshed them.
      for (final dir in [
        'appdata/local',
        'appdata',
        'archive/sub',
        'archive',
      ]) {
        final result = await Process.run('powershell', [
          '-NoProfile',
          '-Command',
          "(Get-Item -LiteralPath '${p.join(tree.path, dir)}').LastWriteTime = "
              "'2019-01-01'",
        ]);
        expect(result.exitCode, 0, reason: '${result.stderr}');
      }

      Future<FullDiskScanResult> scanTree(bool native) async {
        final handle = await spawnFullDiskScan(
          drivePath: tree.path,
          useNativeScanner: native,
        );
        handle.progress.listen((_) {});
        handle.treeSnapshots.listen((_) {});
        return handle.future;
      }

      final dart = await scanTree(false);
      final native = await scanTree(true);
      expect(_insights(native), _insights(dart));
      // Not the whole appdata folder: only what is really old inside it.
      // archive's own files and subfolder are covered by archive itself.
      expect(
        dart.oldLargeItems.map(
          (item) => p.relative(item.path, from: tree.path),
        ),
        ['archive', p.join('appdata', 'local', 'old.bin')],
      );
    },
    skip: skip,
  );

  for (final native in [false, true]) {
    test('each folder knows its newest file (native: $native)', () async {
      final tree = await Directory.systemTemp.createTemp('cb_newest_file_');
      addTearDown(() => tree.delete(recursive: true));
      Future<File> file(String relative, int size, DateTime modified) async {
        final target = File(p.join(tree.path, relative));
        await target.parent.create(recursive: true);
        await target.writeAsBytes(List.filled(size, 0));
        await target.setLastModified(modified);
        // Reading a file is not modifying it.
        await target.setLastAccessed(DateTime(2025));
        return target;
      }

      await file('app/big.bin', 2000, DateTime(2019));
      // Too small for a row of its own: only the roll-up row knows its date.
      final deep = await file('app/deep/er/tiny.log', 10, DateTime(2023, 5, 6));
      await file('old/big.bin', 2000, DateTime(2018));
      await Directory(p.join(tree.path, 'empty')).create();

      Future<FullDiskScanResult> scanTree({
        DiskTreeNode? base,
        List<String> dirty = const [],
      }) async {
        final handle = await spawnFullDiskScan(
          drivePath: tree.path,
          minDisplayEntryBytes: 600,
          useNativeScanner: native,
          baseRoot: base,
          trackedDirtyDirectories: dirty,
          hasTrackedChanges: base != null,
        );
        handle.progress.listen((_) {});
        handle.treeSnapshots.listen((_) {});
        return handle.future;
      }

      DateTime? newest(DiskTreeNode root, String name) => name.isEmpty
          ? root.newestFileModified
          : root.children
                .singleWhere((child) => child.name == name)
                .newestFileModified;

      final full = await scanTree();
      expect(newest(full.root, 'app'), DateTime(2023, 5, 6));
      expect(newest(full.root, 'old'), DateTime(2018));
      expect(newest(full.root, 'empty'), isNull);
      expect(newest(full.root, ''), DateTime(2023, 5, 6));

      // A refresh of one deep folder reaches its ancestors, in both
      // directions.
      await deep.setLastModified(DateTime(2024, 7, 8));
      var next = await scanTree(base: full.root, dirty: [deep.parent.path]);
      expect(next.scanMode, FullDiskScanMode.incremental);
      expect(newest(next.root, 'app'), DateTime(2024, 7, 8));
      expect(newest(next.root, ''), DateTime(2024, 7, 8));
      await deep.delete();
      next = await scanTree(base: next.root, dirty: [deep.parent.path]);
      expect(newest(next.root, 'app'), DateTime(2019));
      expect(newest(next.root, ''), DateTime(2019));
    }, skip: skip);
  }
}

void _expectSameResult(FullDiskScanResult actual, FullDiskScanResult expected) {
  expect(_rows(actual.root), _rows(expected.root));
  expect(actual.nodeCount, expected.nodeCount);
  expect(actual.junkBytes, expected.junkBytes);
  expect(actual.cleanableCount, expected.cleanableCount);
  expect(actual.inaccessible.toSet(), expected.inaccessible.toSet());
  expect(_issues(actual), _issues(expected));
  expect(_insights(actual), _insights(expected));
}

/// Children of equal size may be ordered differently, so compare as a set of
/// rows keyed by path (roll-up rows by their parent).
Set<String> _rows(DiskTreeNode node, [String parent = '']) {
  final key = node.fullPath.isEmpty ? '$parent/<folded>' : node.fullPath;
  final rows = <String>{
    '$key|file=${node.isFile}|size=${node.sizeBytes}|files=${node.fileCount}'
        '|junk=${node.junkCategoryId}|junkBytes=${node.junkBytes}'
        '|hasJunk=${node.hasJunkChildren}|folded=${node.aggregatedItemCount}'
        '|newest=${node.newestFileModifiedMs}',
  };
  for (final child in node.children) {
    rows.addAll(_rows(child, node.fullPath));
  }
  return rows;
}

Set<String> _issues(FullDiskScanResult result) => {
  for (final issue in result.coverageIssues)
    '${issue.reason.name}|${issue.path}|${issue.detail}',
};

List<String> _insights(FullDiskScanResult result) => [
  for (final item in result.oldLargeItems)
    '${item.isFile}|${item.path}|${item.sizeBytes}|${item.lastModified}'
        '|${item.lastAccessed}',
];
