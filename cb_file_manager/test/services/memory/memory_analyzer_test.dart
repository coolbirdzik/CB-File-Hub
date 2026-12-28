import 'package:cb_file_manager/services/memory/memory_analyzer.dart';
import 'package:cb_file_manager/services/memory/memory_models.dart';
import 'package:flutter_test/flutter_test.dart';

const _mb = 1024 * 1024;
const _page = 16384;

void main() {
  test('macOS: Activity Monitor split, footprints grouped by app', () {
    final report = MemoryAnalyzer.parseMacos(
      sysctl:
          'hw.memsize: 25769803776\n'
          'vm.swapusage: total = 36864.00M  used = 35317.56M  '
          'free = 1546.44M  (encrypted)\n'
          'kern.memorystatus_vm_pressure_level: 2\n',
      vmStat:
          'Mach Virtual Memory Statistics: (page size of 16384 bytes)\n'
          'Pages free:                                     7831.\n'
          'Pages wired down:                             389388.\n'
          'Pages purgeable:                                   2.\n'
          'File-backed pages:                            154733.\n'
          'Anonymous pages:                              324918.\n'
          'Pages stored in compressor:                  1042740.\n'
          'Pages occupied by compressor:                 637240.\n',
      top:
          'Processes: 900 total\nPhysMem: 23G used, 120M unused.\n\n'
          'PID    MEM   \n'
          '14326  6183M \n10     2890M+\n11     100M-\n12     500M \n'
          '13     1761M \n14     20M \n15     4123M \n99     10M \n',
      ps:
          '14326 /Applications/Unity/Hub/Editor/6/Unity.app/Contents/MacOS/Unity\n'
          '   10 /Applications/Visual Studio Code.app/Contents/Frameworks/Code Helper (Plugin).app/Contents/MacOS/Code Helper (Plugin)\n'
          '   11 /Applications/Visual Studio Code.app/Contents/MacOS/Electron\n'
          '   12 /opt/flutter/bin/cache/dart-sdk/bin/dart\n'
          '   13 /System/Library/PrivateFrameworks/SkyLight.framework/Resources/WindowServer\n'
          '   14 /usr/libexec/logd\n'
          '   15 /System/Library/Frameworks/Virtualization.framework/Versions/A/XPCServices/com.apple.Virtualization.VirtualMachine.xpc/Contents/MacOS/com.apple.Virtualization.VirtualMachine\n',
    );
    expect(report.totalBytes, 24 * 1024 * _mb);
    expect(report.wiredBytes, 389388 * _page);
    expect(report.compressedBytes, 637240 * _page);
    expect(report.cachedBytes, 154735 * _page);
    expect(report.appBytes, 324916 * _page);
    expect(
      report.usedBytes + report.cachedBytes + report.freeBytes,
      report.totalBytes,
    );
    expect(report.swapUsedBytes, (35317.56 * _mb).round());
    expect(report.pressure, MemoryPressure.warning);
    expect(report.isSwapHeavy, isTrue);
    expect(
      [for (final app in report.apps) (app.name, app.bytes ~/ _mb)],
      [
        ('Unity', 6183),
        ('com.apple.Virtualization.VirtualMachine', 4123),
        // Helpers count for the app that contains them.
        ('Visual Studio Code', 2990),
        ('', 1781),
        ('dart', 500),
        // PID 99 ended before ps ran.
      ],
    );
    expect(report.apps[3].isSystem, isTrue);
    expect(report.apps[2].processes.map((p) => p.pid), [10, 11]);
  });

  test('Windows: one row per executable, Windows itself together', () {
    final report = MemoryAnalyzer.parseWindows(
      '\u{feff}{"totalKb":16777216,"availableKb":1048576,"swapUsedMb":512,'
              '"swapTotalMb":4096,"processes":['
              r'{"pid":1,"name":"chrome","path":"C:\\Apps\\chrome.exe","bytes":300},'
              r'{"pid":2,"name":"chrome","path":"C:\\Apps\\chrome.exe","bytes":200},'
              r'{"pid":3,"name":"svchost","path":"C:\\Windows\\System32\\svchost.exe","bytes":90},'
              '{"pid":4,"name":"System","path":"","bytes":10}]}'
          .replaceFirst('\u{feff}', ''),
    );
    expect(report.usedBytes, 15 * 1024 * _mb);
    expect(report.pressure, MemoryPressure.critical);
    expect(report.swapUsedBytes, 512 * _mb);
    expect(report.isSwapHeavy, isFalse);
    expect(
      [for (final app in report.apps) (app.name, app.bytes, app.isSystem)],
      [('chrome', 500, false), ('', 100, true)],
    );
  });

  test('Linux: anonymous plus swapped memory', () {
    final process = MemoryAnalyzer.parseLinuxStatus(
      7,
      'Name:\tslack\nVmRSS:\t 900 kB\nRssAnon:\t     400 kB\nVmSwap:\t     100 kB\n',
      '/usr/lib/slack/slack (deleted)',
    );
    expect((process.name, process.bytes), ('slack', 500 * 1024));
    final report = MemoryAnalyzer.parseLinux(
      'MemTotal:       1000 kB\nMemFree:         200 kB\n'
      'MemAvailable:    600 kB\nSwapTotal:       500 kB\nSwapFree:        400 kB\n',
      processes: [process],
    );
    expect(report.usedBytes, 400 * 1024);
    expect(report.cachedBytes, 400 * 1024);
    expect(report.freeBytes, 200 * 1024);
    expect(report.swapUsedBytes, 100 * 1024);
    expect(report.pressure, MemoryPressure.normal);
    expect(report.apps.single.name, 'slack');
  });

  test('sizes', () {
    expect(MemoryAnalyzer.parseSize('848K'), 848 * 1024);
    expect(MemoryAnalyzer.parseSize('1.5G'), 1536 * _mb);
    expect(MemoryAnalyzer.parseSize('0B'), 0);
    expect(MemoryAnalyzer.parseSize('N/A'), 0);
  });
}
