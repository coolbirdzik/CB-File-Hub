import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart' as win32;

import 'temp_folder_analysis.dart';

/// Measures each direct child of a temp folder: size, file count, newest
/// activity, and whether its newest files are held open by another process.
///
/// Synchronous and self-contained, so callers run it in an isolate. Windows
/// reads sizes and times straight from FindFirstFileEx; elsewhere it falls
/// back to `stat`, and no open-file probe runs.
class TempFolderProbe {
  TempFolderProbe._();

  /// Newest files per entry tested for being open elsewhere.
  static const int probeFilesPerEntry = 4;

  static ({List<TempEntryMeasure> entries, bool complete}) measure(
    String folder, {
    int maxEntriesTotal = 800000,
    Duration budget = const Duration(seconds: 25),
  }) {
    final deadline = DateTime.now().add(budget);
    var remaining = maxEntriesTotal;
    var complete = true;
    final results = <TempEntryMeasure>[];
    final List<FileSystemEntity> children;
    try {
      children = Directory(folder).listSync(followLinks: false);
    } on FileSystemException {
      return (entries: const <TempEntryMeasure>[], complete: false);
    }
    for (final child in children) {
      final name = child.path.substring(
        child.path.lastIndexOf(RegExp(r'[\\/]')) + 1,
      );
      final outOfBudget = remaining <= 0 || DateTime.now().isAfter(deadline);
      final _Walk walk;
      if (child is Directory) {
        walk = outOfBudget
            ? _Walk.empty()
            : (Platform.isWindows
                  ? _walkWindows(child.path, remaining, deadline)
                  : _walkDart(child.path, remaining, deadline));
        if (outOfBudget) walk.complete = false;
      } else {
        walk = _Walk.empty();
        try {
          final stat = child.statSync();
          walk
            ..bytes = stat.size
            ..files = 1
            ..offer(_activity(stat), child.path);
        } on FileSystemException {
          walk.complete = false;
        }
      }
      remaining -= walk.visited;
      if (!walk.complete) complete = false;
      var locked = 0;
      var probed = 0;
      if (Platform.isWindows) {
        final targets = child is Directory
            ? walk.newestFiles
            : <String>[child.path];
        for (final path in targets) {
          final busy = isOpenElsewhere(path);
          if (busy == null) continue;
          probed++;
          if (busy) locked++;
        }
      }
      results.add(
        TempEntryMeasure(
          path: child.path,
          name: name,
          isDirectory: child is Directory,
          bytes: walk.bytes,
          files: walk.files,
          lastActivity: walk.newest,
          newestPath: walk.newestPath,
          complete: walk.complete,
          lockedFiles: locked,
          probedFiles: probed,
        ),
      );
    }
    return (entries: results, complete: complete);
  }

  /// True when another process holds [path] open in a way that blocks
  /// exclusive access; null when it could not be tested (gone, access
  /// denied). Windows only.
  ///
  /// Asks for DELETE access with no sharing: any other handle that reads,
  /// writes or deletes the file makes that a sharing violation, which is
  /// also what would make deleting it fail. Read access would do the same,
  /// but antivirus scans a file opened for reading, which took seconds for
  /// each large installer or archive.
  static bool? isOpenElsewhere(String path) {
    if (!Platform.isWindows) return null;
    final native = path.toNativeUtf16();
    try {
      final opened = win32.CreateFile(
        win32.PCWSTR(native),
        win32.DELETE,
        win32.FILE_SHARE_NONE,
        null,
        win32.OPEN_EXISTING,
        const win32.FILE_FLAGS_AND_ATTRIBUTES(0),
        null,
      );
      if (opened.value.isValid) {
        win32.CloseHandle(opened.value);
        return false;
      }
      final error = opened.error;
      if (error == win32.ERROR_SHARING_VIOLATION ||
          error == win32.ERROR_LOCK_VIOLATION ||
          error == win32.ERROR_USER_MAPPED_FILE) {
        return true;
      }
      return null;
    } finally {
      calloc.free(native);
    }
  }

  static const int _windowsToUnixEpochTicks = 116444736000000000;

  static DateTime? _fileTime(win32.FILETIME time) {
    final ticks =
        ((time.dwHighDateTime & 0xffffffff) << 32) |
        (time.dwLowDateTime & 0xffffffff);
    if (ticks <= _windowsToUnixEpochTicks) return null;
    return DateTime.fromMicrosecondsSinceEpoch(
      (ticks - _windowsToUnixEpochTicks) ~/ 10,
    );
  }

  static _Walk _walkWindows(String root, int maxEntries, DateTime deadline) {
    const directoryAttribute = 0x10;
    const reparsePointAttribute = 0x400;
    final walk = _Walk.empty();
    try {
      walk.offer(_activity(FileStat.statSync(root)), null);
    } on Object {
      // The children still count.
    }
    final findData = calloc<win32.WIN32_FIND_DATA>();
    final stack = <String>[root];
    try {
      while (stack.isNotEmpty) {
        if (walk.visited >= maxEntries || DateTime.now().isAfter(deadline)) {
          walk.complete = false;
          break;
        }
        final directory = stack.removeLast();
        final search = '$directory\\*'.toNativeUtf16();
        try {
          final handle = win32.FindFirstFileEx(
            win32.PCWSTR(search),
            win32.FindExInfoBasic,
            findData,
            win32.FindExSearchNameMatch,
            win32.FIND_FIRST_EX_LARGE_FETCH,
          ).value;
          if (!handle.isValid) {
            walk.complete = false;
            continue;
          }
          try {
            do {
              final data = findData.ref;
              final name = data.cFileName;
              if (name == '.' || name == '..') continue;
              walk.visited++;
              final path = '$directory\\$name';
              final written = _fileTime(data.ftLastWriteTime);
              final created = _fileTime(data.ftCreationTime);
              final activity = _later(written, created);
              final attributes = data.dwFileAttributes;
              if (attributes & directoryAttribute != 0) {
                walk.offer(activity, null);
                if (attributes & reparsePointAttribute == 0) stack.add(path);
              } else {
                walk
                  ..bytes += (data.nFileSizeHigh << 32) | data.nFileSizeLow
                  ..files += 1
                  ..offer(activity, path);
              }
            } while (win32.FindNextFile(handle, findData).value);
          } finally {
            win32.FindClose(handle);
          }
        } on Object {
          walk.complete = false;
        } finally {
          calloc.free(search);
        }
      }
    } finally {
      calloc.free(findData);
    }
    return walk;
  }

  static _Walk _walkDart(String root, int maxEntries, DateTime deadline) {
    final walk = _Walk.empty();
    try {
      walk.offer(FileStat.statSync(root).modified, null);
    } on Object {
      // The children still count.
    }
    final stack = <Directory>[Directory(root)];
    while (stack.isNotEmpty) {
      if (walk.visited >= maxEntries || DateTime.now().isAfter(deadline)) {
        walk.complete = false;
        break;
      }
      final directory = stack.removeLast();
      try {
        for (final entity in directory.listSync(followLinks: false)) {
          walk.visited++;
          final stat = entity.statSync();
          if (stat.type == FileSystemEntityType.directory) {
            walk.offer(stat.modified, null);
            stack.add(Directory(entity.path));
          } else if (stat.type == FileSystemEntityType.file) {
            walk
              ..bytes += stat.size
              ..files += 1
              ..offer(stat.modified, entity.path);
          }
        }
      } on FileSystemException {
        walk.complete = false;
      }
    }
    return walk;
  }

  /// Windows: the later of write and creation time (`changed` is the
  /// creation time there), so files extracted with old dates still count.
  /// Elsewhere: the modification time.
  static DateTime _activity(FileStat stat) =>
      Platform.isWindows && stat.changed.isAfter(stat.modified)
      ? stat.changed
      : stat.modified;

  static DateTime? _later(DateTime? a, DateTime? b) {
    if (a == null) return b;
    if (b == null) return a;
    return a.isAfter(b) ? a : b;
  }
}

class _Walk {
  int bytes = 0;
  int files = 0;
  int visited = 0;
  bool complete = true;
  DateTime? newest;
  String? newestPath;

  /// The [TempFolderProbe.probeFilesPerEntry] newest files, newest first.
  final List<(DateTime, String)> _newestFiles = [];

  _Walk.empty();

  List<String> get newestFiles => [for (final (_, path) in _newestFiles) path];

  void offer(DateTime? time, String? filePath) {
    if (time == null) return;
    if (newest == null || time.isAfter(newest!)) {
      newest = time;
      if (filePath != null) newestPath = filePath;
    }
    if (filePath == null) return;
    newestPath ??= filePath;
    const keep = TempFolderProbe.probeFilesPerEntry;
    if (_newestFiles.length == keep && !time.isAfter(_newestFiles.last.$1)) {
      return;
    }
    var index = _newestFiles.indexWhere((e) => time.isAfter(e.$1));
    if (index < 0) index = _newestFiles.length;
    _newestFiles.insert(index, (time, filePath));
    if (_newestFiles.length > keep) _newestFiles.removeLast();
  }
}
