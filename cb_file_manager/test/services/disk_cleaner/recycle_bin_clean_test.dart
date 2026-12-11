import 'dart:io';

import 'package:cb_file_manager/helpers/files/trash_manager.dart';
import 'package:cb_file_manager/services/disk_cleaner/cleaner_models.dart';
import 'package:cb_file_manager/services/disk_cleaner/disk_cleaner_service.dart';
import 'package:cb_file_manager/services/disk_cleaner/full_disk_scan_isolate.dart';
import 'package:flutter_test/flutter_test.dart';

class _Trash implements TrashManager {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');

  final binCalls = <List<String>>[];

  @override
  Future<Set<String>> deleteRecycleBinEntries(
    List<String> paths, {
    void Function(String, int, int)? onChunkStart,
    void Function(String, Object)? onError,
    void Function(int)? onBytes,
  }) async {
    binCalls.add(List.of(paths));
    for (final path in paths.where((path) => path.contains('locked'))) {
      onError?.call(path, FileSystemException('In use', path));
    }
    return paths.where((path) => !path.contains('locked')).toSet();
  }
}

JunkItem _binItem(String name) => JunkItem(
  path: 'C:\\\$Recycle.Bin\\S-1-5-21-1\\\$R$name.txt',
  sizeBytes: 10,
  categoryId: 'recycle_bin',
  isRecycleBinItem: true,
);

void main() {
  group('Recycle Bin payload paths', () {
    test('only X:\\\$Recycle.Bin\\<SID>\\\$R… is a payload', () {
      expect(
        TrashManager.isRecycleBinPayloadPath(
          r'C:\$Recycle.Bin\S-1-5-21-1\$RAB12CD.mp4',
        ),
        isTrue,
      );
      expect(
        TrashManager.isRecycleBinPayloadPath(r'd:\$RECYCLE.BIN\S-1\$Rdir'),
        isTrue,
      );
      for (final path in [
        r'C:\$Recycle.Bin\S-1-5-21-1\$IAB12CD.mp4',
        r'C:\$Recycle.Bin\$RAB12CD.mp4',
        r'C:\$Recycle.Bin\S-1\$RAB12CD\inner.txt',
        r'C:\$Recycle.Bin\..\$RAB12CD',
        r'C:\Users\me\$Recycle.Bin\S-1\$RAB12CD',
        r'C:\Temp\$RAB12CD',
        'relative\\\$Recycle.Bin\\S-1\\\$RX',
      ]) {
        expect(
          TrashManager.isRecycleBinPayloadPath(path),
          isFalse,
          reason: path,
        );
      }
    });

    test('with an owner SID, only that user\'s folder qualifies', () {
      const path = r'C:\$Recycle.Bin\S-1-5-21-1\$RAB12CD.mp4';
      expect(
        TrashManager.isRecycleBinPayloadPath(path, ownerSid: 's-1-5-21-1'),
        isTrue,
      );
      expect(
        TrashManager.isRecycleBinPayloadPath(path, ownerSid: 'S-1-5-21-2'),
        isFalse,
      );
    });

    test('reads the current user SID', () {
      expect(TrashManager.currentUserSid(), startsWith('S-1-'));
    }, skip: !Platform.isWindows);

    test('maps a payload to its \$I metadata file', () {
      expect(
        TrashManager.recycleBinMetadataPath(
          r'C:\$Recycle.Bin\S-1-5-21-1\$RAB12CD.mp4',
        ),
        r'C:\$Recycle.Bin\S-1-5-21-1\$IAB12CD.mp4',
      );
    });
  });

  test(
    'cleans Recycle Bin entries in one batch, whatever permanent says',
    () async {
      final trash = _Trash();
      final service = DiskCleanerService.forTesting(
        fullDiskScanSpawner: spawnFullDiskScan,
        trashManager: trash,
      );
      final items = [for (var i = 0; i < 50; i++) _binItem('A$i')];
      final result = await service.cleanJunk(items: items, permanent: false);
      expect(trash.binCalls, [items.map((item) => item.path).toList()]);
      expect(result.succeeded, hasLength(50));
      expect(result.freedBytes, 500);
    },
    // Recycle Bin cleanup is Windows-only: elsewhere CleanerPathSafety
    // rejects bin items, so they never reach the trash manager.
    skip: !Platform.isWindows,
  );

  test('a failed Recycle Bin entry is retried from the bin', () async {
    final trash = _Trash();
    final service = DiskCleanerService.forTesting(
      fullDiskScanSpawner: spawnFullDiskScan,
      trashManager: trash,
    );
    final ok = _binItem('ok');
    final locked = _binItem('locked');
    var prompts = 0;
    final result = await service.cleanJunk(
      items: [ok, locked],
      permanent: false,
      onDeleteFailure: (details) async {
        expect(details.item.path, locked.path);
        return ++prompts == 1
            ? CleanFailureAction.retry
            : CleanFailureAction.skip;
      },
    );
    expect(prompts, 2);
    expect(trash.binCalls, [
      [ok.path, locked.path],
      [locked.path],
    ]);
    expect(result.succeeded, [ok.path]);
    expect(result.skippedByUser, [locked.path]);
  }, skip: !Platform.isWindows);
}
