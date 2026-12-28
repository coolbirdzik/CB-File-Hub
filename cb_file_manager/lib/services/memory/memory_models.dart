enum MemoryPressure { normal, warning, critical }

/// One running process and the memory it holds.
class MemoryProcess {
  final int pid;
  final String name;

  /// Executable path; empty when the system does not tell.
  final String path;
  final int bytes;

  const MemoryProcess({
    required this.pid,
    required this.name,
    required this.path,
    required this.bytes,
  });
}

/// Processes of one app, or of the operating system.
class MemoryApp {
  final String id;
  final String name;

  /// The `.app` bundle or executable, for its icon.
  final String path;
  final bool isSystem;

  /// Largest first.
  final List<MemoryProcess> processes;
  final int bytes;

  MemoryApp({
    required this.id,
    required this.name,
    required this.path,
    required this.processes,
    this.isSystem = false,
  }) : bytes = processes.fold(0, (sum, process) => sum + process.bytes);

  /// Groups [processes] by app, largest first. Helpers inside an app bundle
  /// count for the outermost app; processes of the system become one row.
  static List<MemoryApp> group(
    Iterable<MemoryProcess> processes, {
    required String operatingSystem,
  }) {
    final groups = <String, (String, String, bool, List<MemoryProcess>)>{};
    for (final process in processes) {
      if (process.bytes <= 0) continue;
      final (id, name, path, system) = _owner(process, operatingSystem);
      (groups[id] ??= (name, path, system, [])).$4.add(process);
    }
    return [
      for (final MapEntry(key: id, value: (name, path, system, list))
          in groups.entries)
        MemoryApp(
          id: id,
          name: name,
          path: path,
          isSystem: system,
          processes: list..sort((a, b) => b.bytes.compareTo(a.bytes)),
        ),
    ]..sort((a, b) => b.bytes.compareTo(a.bytes));
  }

  static (String, String, String, bool) _owner(
    MemoryProcess process,
    String operatingSystem,
  ) {
    final path = process.path;
    if (operatingSystem == 'macos') {
      final end = path.indexOf('.app/');
      if (path.startsWith('/') && end > 0) {
        final bundle = path.substring(0, end + 4);
        return (
          bundle,
          bundle.substring(bundle.lastIndexOf('/') + 1, bundle.length - 4),
          bundle,
          false,
        );
      }
      // A virtual machine belongs to the app that started it (Docker, UTM),
      // which macOS does not name; it is no part of the system.
      if (!path.contains('com.apple.Virtualization.VirtualMachine') &&
          const [
            '/System/',
            '/usr/libexec/',
            '/usr/sbin/',
            '/sbin/',
            '/Library/Apple/',
          ].any(path.startsWith)) {
        return ('system', '', '', true);
      }
    } else if (operatingSystem == 'windows') {
      final lower = path.toLowerCase();
      if (path.isEmpty || lower.contains(r':\windows\')) {
        return ('system', '', '', true);
      }
      return (lower, process.name, path, false);
    }
    return ('name:${process.name}', process.name, path, false);
  }
}

/// How the physical memory is used right now, and by what.
class MemoryReport {
  final DateTime takenAt;
  final int totalBytes;

  /// Memory of apps that is neither compressed nor locked.
  final int appBytes;

  /// Locked by the system: never compressed or swapped (macOS).
  final int wiredBytes;

  /// Physical memory holding compressed pages (macOS).
  final int compressedBytes;

  /// File cache, given back as soon as an app needs it.
  final int cachedBytes;
  final int freeBytes;
  final int swapUsedBytes;
  final int swapTotalBytes;
  final MemoryPressure pressure;

  /// Largest first. Counts compressed and swapped memory too, so together
  /// they can be larger than [totalBytes].
  final List<MemoryApp> apps;

  const MemoryReport({
    required this.takenAt,
    required this.totalBytes,
    required this.appBytes,
    this.wiredBytes = 0,
    this.compressedBytes = 0,
    required this.cachedBytes,
    required this.freeBytes,
    required this.swapUsedBytes,
    required this.swapTotalBytes,
    required this.pressure,
    required this.apps,
  });

  int get usedBytes => appBytes + wiredBytes + compressedBytes;

  /// Swap this large means the open apps do not fit in memory.
  bool get isSwapHeavy => totalBytes > 0 && swapUsedBytes >= totalBytes ~/ 4;
}
