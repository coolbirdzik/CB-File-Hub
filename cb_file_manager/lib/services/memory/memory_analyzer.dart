import 'dart:convert';
import 'dart:io';

import 'memory_models.dart';

/// Reads one snapshot of the memory in use. Only reads: no process is
/// touched.
///
/// Per process, the number the system's own monitor shows: the footprint
/// `top` reports on macOS (with compressed and swapped pages, which `ps`
/// leaves out), the private working set on Windows, and anonymous plus
/// swapped memory on Linux. Shared libraries are not counted once per
/// process that way.
class MemoryAnalyzer {
  final Future<ProcessResult> Function(String executable, List<String> args)
  _run;

  MemoryAnalyzer({
    Future<ProcessResult> Function(String executable, List<String> args)? run,
  }) : _run = run ?? _defaultRun;

  static const _timeout = Duration(seconds: 30);

  static Future<ProcessResult> _defaultRun(
    String executable,
    List<String> args,
  ) => Process.run(
    executable,
    args,
    // Decimal points and English labels, whatever the user's language.
    environment: const {'LC_ALL': 'C'},
    stdoutEncoding: const Utf8Codec(allowMalformed: true),
  ).timeout(_timeout);

  Future<MemoryReport> analyze({String? operatingSystem}) =>
      switch (operatingSystem ?? Platform.operatingSystem) {
        'macos' => _macos(),
        'windows' => _windows(),
        'linux' => _linux(),
        final other => throw UnsupportedError('No memory data on $other'),
      };

  Future<String> _output(String executable, List<String> args) async {
    final result = await _run(executable, args);
    if (result.exitCode != 0) {
      throw ProcessException(
        executable,
        args,
        '${result.stderr}'.trim(),
        result.exitCode,
      );
    }
    return '${result.stdout}';
  }

  Future<MemoryReport> _macos() async {
    final [sysctl, vmStat, top, ps] = await Future.wait([
      _output('/usr/sbin/sysctl', [
        'hw.memsize',
        'vm.swapusage',
        'kern.memorystatus_vm_pressure_level',
      ]),
      _output('/usr/bin/vm_stat', const []),
      _output('/usr/bin/top', ['-l', '1', '-stats', 'pid,mem']),
      _output('/bin/ps', ['-axo', 'pid=,comm=']),
    ]);
    return parseMacos(sysctl: sysctl, vmStat: vmStat, top: top, ps: ps);
  }

  static MemoryReport parseMacos({
    required String sysctl,
    required String vmStat,
    required String top,
    required String ps,
    DateTime? now,
  }) {
    int number(String source, String pattern) =>
        int.parse(RegExp(pattern).firstMatch(source)?.group(1) ?? '0');
    final total = number(sysctl, r'hw\.memsize: (\d+)');
    if (total == 0) throw const FormatException('No memory size from sysctl');
    final pageSize = number(vmStat, r'page size of (\d+) bytes');
    int pages(String label) =>
        number(vmStat, '${RegExp.escape(label)}:\\s+(\\d+)') * pageSize;
    int swap(String label) => parseSize(
      RegExp('$label = ([\\d.]+[KMGT]?)').firstMatch(sysctl)?.group(1) ?? '',
    );

    // The same split as Activity Monitor.
    final purgeable = pages('Pages purgeable');
    final wired = pages('Pages wired down');
    final compressed = pages('Pages occupied by compressor');
    final cached = pages('File-backed pages') + purgeable;
    final app = _atLeastZero(pages('Anonymous pages') - purgeable);

    final names = <int, String>{};
    for (final line in ps.split('\n')) {
      final match = RegExp(r'^\s*(\d+)\s+(.+?)\s*$').firstMatch(line);
      if (match != null) names[int.parse(match[1]!)] = match[2]!;
    }
    final processes = <MemoryProcess>[];
    for (final line in top.split('\n')) {
      final match = RegExp(
        r'^\s*(\d+)\s+([\d.]+[BKMGT]?)[+-]?\s*$',
      ).firstMatch(line);
      if (match == null) continue;
      final pid = int.parse(match[1]!);
      final path = names[pid];
      // Ended between the two commands.
      if (path == null) continue;
      processes.add(
        MemoryProcess(
          pid: pid,
          name: _basename(path),
          path: path,
          bytes: parseSize(match[2]!),
        ),
      );
    }
    return MemoryReport(
      takenAt: now ?? DateTime.now(),
      totalBytes: total,
      appBytes: app,
      wiredBytes: wired,
      compressedBytes: compressed,
      cachedBytes: cached,
      freeBytes: _atLeastZero(total - app - wired - compressed - cached),
      swapUsedBytes: swap('used'),
      swapTotalBytes: swap('total'),
      pressure: switch (number(sysctl, r'pressure_level: (\d+)')) {
        >= 4 => MemoryPressure.critical,
        >= 2 => MemoryPressure.warning,
        _ => MemoryPressure.normal,
      },
      apps: MemoryApp.group(processes, operatingSystem: 'macos'),
    );
  }

  static const _windowsScript = r'''
$ErrorActionPreference='SilentlyContinue'
[Console]::OutputEncoding=[Text.Encoding]::UTF8
$os=Get-CimInstance Win32_OperatingSystem
$page=Get-CimInstance Win32_PageFileUsage
$private=@{}
Get-CimInstance Win32_PerfRawData_PerfProc_Process | ForEach-Object { $private[[int]$_.IDProcess]=$_.WorkingSetPrivate }
$processes=@(Get-Process | Where-Object { $_.Id -ne 0 } | ForEach-Object {
  $bytes=$private[[int]$_.Id]; if ($null -eq $bytes) { $bytes=$_.WorkingSet64 }
  [pscustomobject]@{pid=$_.Id;name=$_.ProcessName;path=[string]$_.Path;bytes=[long]$bytes}
})
[pscustomobject]@{
  totalKb=[long]$os.TotalVisibleMemorySize
  availableKb=[long]$os.FreePhysicalMemory
  swapUsedMb=[long]($page | Measure-Object CurrentUsage -Sum).Sum
  swapTotalMb=[long]($page | Measure-Object AllocatedBaseSize -Sum).Sum
  processes=$processes
} | ConvertTo-Json -Depth 3 -Compress
''';

  Future<MemoryReport> _windows() async => parseWindows(
    await _output('powershell.exe', [
      '-NoProfile',
      '-NonInteractive',
      '-Command',
      _windowsScript,
    ]),
  );

  static MemoryReport parseWindows(String json, {DateTime? now}) {
    final data = jsonDecode(json.trim()) as Map<String, dynamic>;
    int number(Object? value) => value is num ? value.toInt() : 0;
    final total = number(data['totalKb']) * 1024;
    if (total == 0) throw const FormatException('No memory size from Windows');
    final available = number(data['availableKb']) * 1024;
    return MemoryReport(
      takenAt: now ?? DateTime.now(),
      totalBytes: total,
      appBytes: _atLeastZero(total - available),
      // Windows reports its file cache as part of the available memory.
      cachedBytes: 0,
      freeBytes: available,
      swapUsedBytes: number(data['swapUsedMb']) * 1024 * 1024,
      swapTotalBytes: number(data['swapTotalMb']) * 1024 * 1024,
      pressure: _pressureOf(available, total),
      apps: MemoryApp.group([
        for (final process in (data['processes'] as List? ?? const []))
          if (process is Map)
            MemoryProcess(
              pid: number(process['pid']),
              name: '${process['name']}',
              path: '${process['path'] ?? ''}',
              bytes: number(process['bytes']),
            ),
      ], operatingSystem: 'windows'),
    );
  }

  Future<MemoryReport> _linux() async {
    final processes = <MemoryProcess>[];
    await for (final entry in Directory('/proc').list(followLinks: false)) {
      final pid = int.tryParse(_basename(entry.path));
      if (pid == null) continue;
      try {
        final status = await File('${entry.path}/status').readAsString();
        var path = '';
        try {
          path = await Link('${entry.path}/exe').target();
        } on FileSystemException {
          // Another user's process.
        }
        processes.add(parseLinuxStatus(pid, status, path));
      } on FileSystemException {
        // Ended meanwhile.
      }
    }
    return parseLinux(
      await File('/proc/meminfo').readAsString(),
      processes: processes,
    );
  }

  static int _kb(String source, String label) =>
      int.parse(
        RegExp(
              '^$label:\\s+(\\d+) kB',
              multiLine: true,
            ).firstMatch(source)?.group(1) ??
            '0',
      ) *
      1024;

  static MemoryProcess parseLinuxStatus(int pid, String status, String path) {
    final name =
        RegExp(
          r'^Name:\s+(.+)$',
          multiLine: true,
        ).firstMatch(status)?.group(1) ??
        '$pid';
    // An updated or removed program keeps running from its old file.
    const deleted = ' (deleted)';
    final executable = path.endsWith(deleted)
        ? path.substring(0, path.length - deleted.length)
        : path;
    return MemoryProcess(
      pid: pid,
      name: executable.isEmpty ? name : _basename(executable),
      path: executable,
      bytes: _kb(status, 'RssAnon') + _kb(status, 'VmSwap'),
    );
  }

  static MemoryReport parseLinux(
    String meminfo, {
    required List<MemoryProcess> processes,
    DateTime? now,
  }) {
    final total = _kb(meminfo, 'MemTotal');
    if (total == 0) throw const FormatException('No memory size in meminfo');
    final available = _kb(meminfo, 'MemAvailable');
    final free = _kb(meminfo, 'MemFree');
    final swapTotal = _kb(meminfo, 'SwapTotal');
    return MemoryReport(
      takenAt: now ?? DateTime.now(),
      totalBytes: total,
      appBytes: _atLeastZero(total - available),
      cachedBytes: _atLeastZero(available - free),
      freeBytes: free < available ? free : available,
      swapUsedBytes: _atLeastZero(swapTotal - _kb(meminfo, 'SwapFree')),
      swapTotalBytes: swapTotal,
      pressure: _pressureOf(available, total),
      apps: MemoryApp.group(processes, operatingSystem: 'linux'),
    );
  }

  static MemoryPressure _pressureOf(int available, int total) =>
      switch (available / total) {
        < 0.08 => MemoryPressure.critical,
        < 0.18 => MemoryPressure.warning,
        _ => MemoryPressure.normal,
      };

  /// `6183M`, `848K`, `35317.56M` → bytes.
  static int parseSize(String text) {
    final match = RegExp(r'^([\d.]+)([BKMGT]?)$').firstMatch(text);
    final value = double.tryParse(match?.group(1) ?? '');
    if (value == null) return 0;
    final unit = switch (match!.group(2)) {
      'K' => 1 << 10,
      'M' => 1 << 20,
      'G' => 1 << 30,
      'T' => 1 << 40,
      _ => 1,
    };
    return (value * unit).round();
  }

  static int _atLeastZero(int value) => value < 0 ? 0 : value;

  static String _basename(String path) =>
      path.substring(path.lastIndexOf(RegExp(r'[\\/]')) + 1);
}
