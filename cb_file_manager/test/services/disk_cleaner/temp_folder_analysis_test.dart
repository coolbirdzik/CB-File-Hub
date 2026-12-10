import 'dart:io';

import 'package:cb_file_manager/services/app_insights/app_insights_models.dart';
import 'package:cb_file_manager/services/disk_cleaner/app_storage/running_processes.dart';
import 'package:cb_file_manager/services/disk_cleaner/cleaner_installed_apps.dart';
import 'package:cb_file_manager/services/disk_cleaner/temp_folder_analysis.dart';
import 'package:cb_file_manager/services/disk_cleaner/temp_folder_probe.dart';
import 'package:flutter_test/flutter_test.dart';

const String _temp = r'C:\Users\me\AppData\Local\Temp';

void main() {
  final now = DateTime(2026, 12, 9, 12);

  TempEntryMeasure entry(
    String name, {
    int ageDays = 20,
    int bytes = 1024,
    bool dir = true,
    int locked = 0,
    bool complete = true,
    String? newest,
  }) => TempEntryMeasure(
    path: '$_temp\\$name',
    name: name,
    isDirectory: dir,
    bytes: bytes,
    files: 1,
    lastActivity: now.subtract(Duration(days: ageDays)),
    newestPath: newest,
    complete: complete,
    lockedFiles: locked,
    probedFiles: locked > 0 ? 4 : 0,
  );

  TempFolderClassifier classifier({
    List<String> running = const [],
    bool unknown = false,
    List<InstalledAppInfo> apps = const [],
    Map<String, AppUsageEvidence> usage = const {},
  }) => TempFolderClassifier(
    now: now,
    processes: unknown
        ? const RunningProcesses.unknown('windows')
        : RunningProcesses(operatingSystem: 'windows', executables: running),
    apps: apps.isEmpty ? null : CleanerInstalledApps(apps),
    usage: usage,
  );

  group('verdicts come from evidence only', () {
    test('files open in another process are kept, whatever their age', () {
      final result = classifier().assess(
        entry('SomeVendorCache', ageDays: 90, locked: 2),
      );
      expect(result.verdict, TempVerdict.keep);
      expect(result.reasons, contains(TempReason.openFiles));
    });

    test('changed today is kept, changed this week needs review', () {
      expect(
        classifier().assess(entry('Vendor', ageDays: 0)).verdict,
        TempVerdict.keep,
      );
      final week = classifier().assess(entry('Vendor', ageDays: 3));
      expect(week.verdict, TempVerdict.review);
      expect(week.reasons.first, TempReason.changedThisWeek);
    });

    test('a running owner keeps recent folders in review', () {
      final result = classifier(
        running: ['terabox.exe', 'teraboxhost.exe'],
      ).assess(entry('TeraBox', ageDays: 12));
      expect(result.ownerRunning, isTrue);
      expect(result.verdict, TempVerdict.review);
      expect(result.reasons, contains(TempReason.ownerRunning));
    });

    test('old folders of a closed app can be cleaned', () {
      // `discord…` is a known %TEMP% prefix, so the owner is Discord.
      final result = classifier(
        running: ['explorer.exe'],
      ).assess(entry('discord_update', ageDays: 18));
      expect(result.owner, 'Discord');
      expect(result.ownerRunning, isFalse);
      expect(result.verdict, TempVerdict.clean);
      expect(result.reasons, [TempReason.unchangedOneWeek]);
    });

    test('a folder name is not an owner, and short words do not match', () {
      final result = classifier(
        running: ['explorer.exe', 'cb_file_hub.exe', 'textinputhost.exe'],
      ).assess(entry('cb-file-hub-ram-20261121', ageDays: 17));
      expect(result.owner, isNull);
      expect(result.ownerRunning, isNull);
      expect(result.verdict, TempVerdict.clean);
      // Unknown is said, not "not running".
      expect(result.reasons, contains(TempReason.ownerUnknown));

      final named = classifier(
        running: ['teraboxhost.exe'],
      ).assess(entry('TeraBox', ageDays: 2));
      expect(named.ownerRunning, isTrue);
      expect(named.runningProcess, 'teraboxhost.exe');
    });

    test('per-run folders are cleanable while their tool runs', () {
      final result = classifier(
        running: ['dart.exe'],
      ).assess(entry('flutter_tools.a1dd6790', ageDays: 5 + 10));
      expect(result.owner, 'Flutter');
      expect(result.ownerRunning, isTrue);
      expect(result.verdict, TempVerdict.clean);
      expect(
        result.reasons,
        containsAll([TempReason.perRunFolder, TempReason.ownerRunning]),
      );
      // The newest one, written today, stays.
      expect(
        classifier(
          running: ['dart.exe'],
        ).assess(entry('flutter_tools.30e8d1cc', ageDays: 0)).verdict,
        TempVerdict.keep,
      );
    });

    test('an unreadable process list never yields CLEAN for recent items', () {
      final result = classifier(
        unknown: true,
      ).assess(entry('SomeVendorCache', ageDays: 12));
      expect(result.ownerRunning, isNull);
      expect(result.verdict, TempVerdict.review);
      expect(result.reasons.first, TempReason.processesUnknown);
    });

    test('inside a tool folder, the folder name links children to the app', () {
      final inside =
          TempFolderClassifier(
            now: now,
            processes: const RunningProcesses(
              operatingSystem: 'windows',
              executables: ['claude.exe'],
            ),
            contextName: 'claude',
          ).assess(
            TempEntryMeasure(
              path: '$_temp\\claude\\7f8f67a5c0c844a5',
              name: '7f8f67a5c0c844a5',
              isDirectory: true,
              bytes: 1,
              files: 1,
              lastActivity: now.subtract(const Duration(days: 11)),
            ),
          );
      expect(inside.ownerRunning, isTrue);
      expect(inside.runningProcess, 'claude.exe');
      expect(inside.verdict, TempVerdict.review);
    });

    test('a partial walk needs review', () {
      final result = classifier().assess(
        entry('Huge', ageDays: 40, complete: false),
      );
      expect(result.verdict, TempVerdict.review);
      expect(result.reasons.first, TempReason.partial);
    });

    test('installed apps give owner, running state and last launch', () {
      const app = InstalledAppInfo(
        id: 'docker',
        displayName: 'Docker Desktop',
        source: InstalledAppSource.win32,
        executablePaths: [r'C:\Program Files\Docker\Docker Desktop.exe'],
      );
      final opened = now.subtract(const Duration(days: 2));
      final result = classifier(
        running: ['docker desktop.exe'],
        apps: [app],
        usage: {
          'docker': AppUsageEvidence(
            lastOpenedAt: opened,
            source: AppUsageSource.prefetch,
          ),
        },
      ).assess(entry('DockerDesktop', ageDays: 18));
      expect(result.installed, isTrue);
      expect(result.owner, 'Docker Desktop');
      expect(result.ownerRunning, isTrue);
      expect(result.ownerLastOpened, opened);
      expect(result.verdict, TempVerdict.review);
    });
  });

  group('families group run-specific names', () {
    String family(String name, {bool dir = true}) =>
        TempFolderClassifier.familyOf(name, isDirectory: dir);

    test('known patterns', () {
      expect(family('flutter_tools.a0df2dfe'), 'flutter_tools.*');
      expect(family('scoped_dir47452_1978606986'), 'scoped_dir*');
      expect(
        family('8b1f0c2e-1234-4abc-9def-0123456789ab', dir: true),
        '{GUID}',
      );
      expect(family('wct907E.tmp', dir: false), '*.tmp');
      expect(family('msi1a2b.log', dir: false), '*.log');
    });

    test('hashes, dates and ids become *', () {
      expect(family('cb-file-hub-ram-20261121'), 'cb-file-hub-ram-*');
      expect(
        family('aot-archive-sort-d7cc6f51-6500-4b86-a712-ea0823968081'),
        'aot-archive-sort-*',
      );
      expect(family('taste-skill-shoot-37044'), 'taste-skill-shoot-*');
      expect(family('TeraBox'), 'TeraBox');
      expect(family('cb_file_manager7a46bfca'), 'cb_file_manager*');
      expect(family('fswatch-probe-02ZPVB'), 'fswatch-probe-*');
      expect(family('shot-SLHsHr'), 'shot-*');
      expect(
        family('vscode-stable-system-x64-kqyert7xz9'),
        'vscode-stable-system-x64-*',
      );
      expect(family('d86b8582c1aa0285'), '<random name>');
      expect(family('DockerDesktop'), 'DockerDesktop');
      expect(family('node-compile-cache'), 'node-compile-cache');
    });

    test('analyze groups by family and owner, largest first', () {
      final analysis = classifier(running: ['dart.exe']).analyze(_temp, [
        entry('flutter_tools.aaaa1111', bytes: 300, ageDays: 9),
        entry('flutter_tools.bbbb2222', bytes: 500, ageDays: 0),
        entry('DockerDesktop', bytes: 2000, ageDays: 18),
      ]);
      expect(analysis.groups.map((g) => g.family), [
        'DockerDesktop',
        'flutter_tools.*',
      ]);
      final flutter = analysis.groups[1];
      expect(flutter.entries, hasLength(2));
      expect(flutter.countOf(TempVerdict.clean), 1);
      expect(flutter.countOf(TempVerdict.keep), 1);
      expect(flutter.bytesOf(TempVerdict.clean), 300);
    });
  });

  group('TempFolderProbe', () {
    late Directory root;
    setUp(() => root = Directory.systemTemp.createTempSync('temp_probe_'));
    tearDown(() => root.deleteSync(recursive: true));

    test('measures size, files and newest activity of each entry', () {
      final cache = Directory('${root.path}${Platform.pathSeparator}AppCache')
        ..createSync();
      File(
        '${cache.path}${Platform.pathSeparator}a.bin',
      ).writeAsBytesSync(List.filled(1000, 1));
      final nested = Directory('${cache.path}${Platform.pathSeparator}sub')
        ..createSync();
      File(
        '${nested.path}${Platform.pathSeparator}b.bin',
      ).writeAsBytesSync(List.filled(500, 2));
      File(
        '${root.path}${Platform.pathSeparator}setup.log',
      ).writeAsStringSync('hello');

      final result = TempFolderProbe.measure(root.path);
      expect(result.complete, isTrue);
      final byName = {for (final e in result.entries) e.name: e};
      expect(byName.keys, containsAll(['AppCache', 'setup.log']));
      expect(byName['AppCache']!.isDirectory, isTrue);
      expect(byName['AppCache']!.bytes, 1500);
      expect(byName['AppCache']!.files, 2);
      expect(byName['AppCache']!.lastActivity, isNotNull);
      expect(byName['setup.log']!.isDirectory, isFalse);
      expect(byName['setup.log']!.bytes, 5);
    });

    test('a file held open by a process is reported as open', () async {
      final dir = Directory('${root.path}${Platform.pathSeparator}Busy')
        ..createSync();
      final file = File('${dir.path}${Platform.pathSeparator}busy.db')
        ..writeAsStringSync('x');
      final handle = file.openSync(mode: FileMode.append);
      try {
        final busy = TempFolderProbe.measure(
          root.path,
        ).entries.singleWhere((e) => e.name == 'Busy');
        expect(busy.probedFiles, greaterThan(0));
        expect(busy.lockedFiles, 1);
      } finally {
        handle.closeSync();
      }
      final free = TempFolderProbe.measure(
        root.path,
      ).entries.singleWhere((e) => e.name == 'Busy');
      expect(free.lockedFiles, 0);
    }, skip: Platform.isWindows ? false : 'Open-file probe is Windows only');
  });
}
