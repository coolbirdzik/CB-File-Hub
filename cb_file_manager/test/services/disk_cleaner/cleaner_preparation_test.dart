import 'dart:io';

import 'package:cb_file_manager/helpers/files/trash_manager.dart';
import 'package:cb_file_manager/helpers/files/windows_file_operations.dart';
import 'package:cb_file_manager/services/disk_cleaner/cleaner_models.dart';
import 'package:cb_file_manager/services/disk_cleaner/cleaner_safety.dart';
import 'package:cb_file_manager/services/disk_cleaner/disk_cleaner_service.dart';
import 'package:cb_file_manager/services/disk_cleaner/full_disk_scan_isolate.dart';
import 'package:cb_native/cb_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

class _Trash implements TrashManager {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
  final paths = <String>[];
  void Function()? beforeDelete;

  @override
  Future<Set<String>> deleteMultiplePermanently(
    List<String> filePaths, {
    int chunkSize = 200,
    void Function(String, int, int)? onChunkStart,
    void Function(int, int)? onChunkDone,
    void Function(String, Object)? onError,
    Duration? timeoutOverride,
    bool useNative = true,
    void Function(int)? onBytes,
  }) async {
    beforeDelete?.call();
    paths.addAll(filePaths);
    return filePaths.toSet();
  }
}

/// Reports in-flight progress like the native batch does and fails one path,
/// so the service's per-item bookkeeping runs after the batch.
class _ProgressTrash implements TrashManager {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();

  @override
  Future<Set<String>> deleteMultiplePermanently(
    List<String> filePaths, {
    int chunkSize = 200,
    void Function(String, int, int)? onChunkStart,
    void Function(int, int)? onChunkDone,
    void Function(String, Object)? onError,
    Duration? timeoutOverride,
    bool useNative = true,
    void Function(int)? onBytes,
  }) async {
    final ok = <String>{};
    for (var i = 0; i < filePaths.length; i++) {
      final path = filePaths[i];
      if (i == 0) {
        onError?.call(path, FileSystemException('locked', path));
      } else {
        ok.add(path);
      }
      onChunkStart?.call(path, i + 1, filePaths.length);
    }
    return ok;
  }
}

/// Streams removed bytes while one large folder is still being deleted, the
/// way the Rust job reports counter 3.
class _StreamingTrash implements TrashManager {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();

  @override
  Future<Set<String>> deleteMultiplePermanently(
    List<String> filePaths, {
    int chunkSize = 200,
    void Function(String, int, int)? onChunkStart,
    void Function(int, int)? onChunkDone,
    void Function(String, Object)? onError,
    Duration? timeoutOverride,
    bool useNative = true,
    void Function(int)? onBytes,
  }) async {
    for (final removed in [30, 60, 90]) {
      onBytes?.call(removed);
      onChunkStart?.call('${filePaths.first}/inner$removed', 0, 2);
    }
    // Native counters cover file bytes only; never past the batch size.
    onBytes?.call(500);
    for (var i = 0; i < filePaths.length; i++) {
      onChunkStart?.call(filePaths[i], i + 1, filePaths.length);
    }
    return filePaths.toSet();
  }
}

/// Reports one Recycle Bin batch the way the Windows Shell does: it counts
/// the targets' files, then moves each target in one step.
class _ShellTrash implements TrashManager {
  Duration? timeout;

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();

  @override
  Future<Set<String>> moveMultipleToTrashBatched(
    List<String> filePaths, {
    int chunkSize = 200,
    void Function(String, int, int)? onChunkStart,
    void Function(int, int)? onChunkDone,
    Duration? timeoutOverride,
    void Function(String, Object)? onError,
    void Function(ShellDeleteProgress)? onProgress,
  }) async {
    timeout = timeoutOverride;
    for (final counted in [250, 500, 1000]) {
      onProgress?.call(ShellDeleteProgress(ticks: counted));
    }
    onProgress?.call(
      ShellDeleteProgress(
        ticks: 1001,
        total: 1001,
        currentPath: filePaths.first,
      ),
    );
    onProgress?.call(
      ShellDeleteProgress(
        ticks: 1003,
        total: 1001,
        done: 1000,
        completed: 1,
        currentPath: filePaths.last,
      ),
    );
    return filePaths.toSet();
  }
}

void main() {
  late Directory root;
  setUp(() async {
    // All desktop rule tables allow this npm download-cache root. System
    // temp is not a cleanable rule root on Linux/macOS.
    final home =
        Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME']!;
    final cache = await Directory(
      p.join(home, '.npm', '_cacache'),
    ).create(recursive: true);
    root = await cache.createTemp('cb_cleaner_preparation_');
    for (var i = 0; i < 4; i++) {
      final dir = Directory(p.join(root.path, 'folder$i'))..createSync();
      for (var j = 0; j < 4; j++) {
        File(p.join(dir.path, 'file$j.tmp')).writeAsStringSync('cache');
      }
    }
  });
  tearDown(() => root.delete(recursive: true));

  test(
    'preparation reports found files before deletion and preserves container folders',
    () async {
      final trash = _Trash();
      final events = <(int, int, String?)>[];
      trash.beforeDelete = () {
        final preparing = events.where((event) => event.$2 == 0).toList();
        expect(preparing.first.$1, 0);
        expect(preparing.last.$1, 16);
        expect(preparing.last.$3, root.path);
        expect(
          preparing.map((event) => event.$1),
          orderedEquals(preparing.map((event) => event.$1).toList()..sort()),
        );
      };
      final service = DiskCleanerService.forTesting(
        fullDiskScanSpawner: spawnFullDiskScan,
        trashManager: trash,
      );
      expect(
        CleanerPathSafety.isPathSafeToDelete(root.path),
        isTrue,
        reason: 'The fixture must be under an allowed cache root on this host',
      );
      final report = await service.cleanJunk(
        items: [
          JunkItem(
            path: root.path,
            sizeBytes: 80,
            categoryId: 'package_download_cache',
            isContainerOnly: true,
          ),
        ],
        permanent: true,
        onProgress: (done, total, path) => events.add((done, total, path)),
      );
      expect(report.skippedUnsafe, isEmpty);
      expect(report.succeeded, hasLength(16));
      expect(trash.paths.toSet(), report.succeeded.toSet());
      expect(trash.paths, isNot(contains(root.path)));
      expect(trash.paths.every((path) => p.isWithin(root.path, path)), isTrue);
      expect(events.firstWhere((event) => event.$2 > 0).$1, 0);
      expect(events.last.$1, events.last.$2);
      expect(root.existsSync(), isTrue);
    },
  );

  test(
    'delete progress never moves backward and reaches total with duplicates',
    () async {
      final service = DiskCleanerService.forTesting(
        fullDiskScanSpawner: spawnFullDiskScan,
        trashManager: _ProgressTrash(),
      );
      final target = JunkItem(
        path: root.path,
        sizeBytes: 80,
        categoryId: 'package_download_cache',
        isContainerOnly: true,
      );
      final events = <(int, int)>[];
      final report = await service.cleanJunk(
        // The same target twice yields duplicate expanded paths.
        items: [target, target],
        permanent: true,
        onProgress: (done, total, _) => events.add((done, total)),
        onDeleteFailure: (_) async => CleanFailureAction.skip,
      );

      expect(report.succeeded, hasLength(15));
      expect(report.skippedByUser, hasLength(1));
      final deleting = events.where((event) => event.$2 > 0).toList();
      expect(deleting, isNotEmpty);
      final total = deleting.first.$2;
      expect(total, 32);
      for (var i = 1; i < deleting.length; i++) {
        expect(deleting[i].$2, total);
        expect(
          deleting[i].$1,
          greaterThanOrEqualTo(deleting[i - 1].$1),
          reason: 'progress went backward at event $i: $deleting',
        );
      }
      expect(deleting.last.$1, total);
    },
  );

  test(
    'size-weighted progress moves while one large folder is still deleted',
    () async {
      final big = Directory(p.join(root.path, 'folder0'));
      final small = File(p.join(root.path, 'folder1', 'file0.tmp'));
      final service = DiskCleanerService.forTesting(
        fullDiskScanSpawner: spawnFullDiskScan,
        trashManager: _StreamingTrash(),
      );
      final events = <(int done, int doneBytes, int totalBytes, String?)>[];
      var bytes = (0, 0);
      final report = await service.cleanJunk(
        items: [
          JunkItem(
            path: big.path,
            sizeBytes: 100,
            categoryId: 'selected_item',
            isUserSelected: true,
          ),
          JunkItem(
            path: small.path,
            sizeBytes: 20,
            categoryId: 'selected_item',
            isUserSelected: true,
          ),
        ],
        permanent: true,
        onBytesProgress: (done, total) => bytes = (done, total),
        onProgress: (done, total, path) {
          if (total > 0) events.add((done, bytes.$1, bytes.$2, path));
        },
      );

      expect(report.succeeded, hasLength(2));
      expect(events.every((event) => event.$3 == 120), isTrue);
      // Bytes rise while no target has finished yet, with the inner file
      // being removed shown as the current path.
      final midFolder = events.where((e) => e.$1 == 0 && e.$2 > 0).toList();
      expect(midFolder.map((e) => e.$2), containsAllInOrder([30, 60, 90]));
      expect(midFolder.last.$4, '${big.path}/inner90');
      for (var i = 1; i < events.length; i++) {
        expect(events[i].$2, greaterThanOrEqualTo(events[i - 1].$2));
      }
      expect(events.last.$2, 120);
      expect(events.last.$1, 2);
    },
  );

  test(
    'recycling a large folder advances while the Shell is still counting it',
    () async {
      final trash = _ShellTrash();
      final service = DiskCleanerService.forTesting(
        fullDiskScanSpawner: spawnFullDiskScan,
        trashManager: trash,
      );
      var shell = (null as double?, 0);
      var bytes = 0;
      final events = <(int done, double fraction, int counted, int bytes)>[];
      final report = await service.cleanJunk(
        items: [
          JunkItem(
            path: p.join(root.path, 'folder0'),
            sizeBytes: 900,
            fileCount: 1000,
            categoryId: 'selected_item',
            isUserSelected: true,
          ),
          JunkItem(
            path: p.join(root.path, 'folder1', 'file0.tmp'),
            sizeBytes: 100,
            fileCount: 1,
            categoryId: 'selected_item',
            isUserSelected: true,
          ),
        ],
        permanent: false,
        onShellProgress: (fraction, counted) => shell = (fraction, counted),
        onBytesProgress: (done, _) => bytes = done,
        onProgress: (done, total, _) {
          if (total > 0) events.add((done, shell.$1!, shell.$2, bytes));
        },
      );

      expect(report.succeeded, hasLength(2));
      final counting = events.where((event) => event.$3 > 0).toList();
      expect(counting.map((event) => event.$3), [250, 500, 1000]);
      // The bar moves, but no byte is claimed before a folder has moved.
      expect(counting.first.$2, greaterThan(0));
      expect(counting.last.$2, greaterThan(counting.first.$2));
      expect(counting.every((event) => event.$4 == 0), isTrue);
      expect(events.any((event) => event.$1 == 1 && event.$4 == 900), isTrue);
      for (var i = 1; i < events.length; i++) {
        expect(events[i].$2, greaterThanOrEqualTo(events[i - 1].$2));
      }
      expect(events.last.$2, 1);
      expect(events.last.$3, 0);
      expect(trash.timeout, isNull);
    },
  );

  test(
    'parallel streamed Rust walk matches buffered paths, stats and timestamps',
    () async {
      final buffered = await NativeFs.walk(roots: [root.path], stats: true);
      expect(buffered, isNotNull);
      final streamed = <NativeWalkEntry>[];
      final output = await NativeFs.walk(
        roots: [root.path],
        stats: true,
        parallel: true,
        onEntries: streamed.addAll,
      );
      expect(output, isEmpty);
      expect(streamed, hasLength(16));
      expect(
        {for (final e in streamed) e.path: (e.size, e.modifiedMs)},
        {for (final e in buffered!) e.path: (e.size, e.modifiedMs)},
      );
    },
    skip: CbNative.isAvailable ? false : 'Rust library not built',
  );
}
