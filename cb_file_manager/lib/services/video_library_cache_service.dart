import 'dart:convert';
import 'dart:io';
import 'package:cb_native/cb_native.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Disk-persisted cache for video library file lists.
/// Each library is stored as a separate JSON file so we don't load
/// all libraries' file lists into memory at once.
///
/// Cache invalidation:
/// - invalidateLibrary(libraryId) → re-scan on next open
/// - clearAll() → wipe all cached library file lists
class VideoLibraryCacheService {
  static const String _cacheDirName = 'video_library_cache';
  static VideoLibraryCacheService? _instance;

  static VideoLibraryCacheService get instance {
    _instance ??= VideoLibraryCacheService._();
    return _instance!;
  }

  VideoLibraryCacheService._();

  String? _cacheDirPath;

  Future<Directory> get _cacheDir async {
    if (_cacheDirPath != null) return Directory(_cacheDirPath!);
    final dir = await getApplicationDocumentsDirectory();
    final cacheDir = Directory('${dir.path}/$_cacheDirName');
    if (!await cacheDir.exists()) {
      await cacheDir.create(recursive: true);
    }
    _cacheDirPath = cacheDir.path;
    return cacheDir;
  }

  String _cacheFileName(int libraryId) => 'library_$libraryId.json';

  Future<File> _cacheFile(int libraryId) async {
    final dir = await _cacheDir;
    return File('${dir.path}/${_cacheFileName(libraryId)}');
  }

  /// Validate a screenful first. Keep native batches large after that, but
  /// bound concurrent filesystem calls when falling back to Dart.
  Stream<String> loadCachedFiles(int libraryId) async* {
    final List<String> paths;
    try {
      final file = await _cacheFile(libraryId);
      if (!await file.exists()) return;
      final content = await file.readAsString();
      paths = content.length > 65536
          ? await compute(_decodePaths, content)
          : _decodePaths(content);
    } catch (e) {
      debugPrint('VideoLibraryCache: failed to read library $libraryId: $e');
      return;
    }

    var offset = 0;
    var batchSize = 48;
    while (offset < paths.length) {
      final batch = paths.sublist(
        offset,
        (offset + batchSize).clamp(0, paths.length),
      );
      offset += batch.length;
      final native = await NativeFs.filesExist(batch);
      final exists =
          native ?? await Future.wait(batch.map((p) => File(p).exists()));
      for (var i = 0; i < batch.length; i++) {
        if (exists[i]) yield batch[i];
      }
      batchSize = native == null ? 48 : 512;
    }
  }

  static List<String> _decodePaths(String content) {
    final data = jsonDecode(content) as Map<String, dynamic>;
    // Older caches may contain duplicate manual and scanned entries.
    return (data['files'] as List).cast<String>().toSet().toList();
  }

  /// Save the file list for a library to disk cache.
  Future<void> saveFiles(int libraryId, List<String> filePaths) async {
    try {
      final file = await _cacheFile(libraryId);
      final data = {
        'libraryId': libraryId,
        'savedAt': DateTime.now().toIso8601String(),
        'files': filePaths,
      };
      final content = filePaths.length > 512
          ? await compute(jsonEncode, data)
          : jsonEncode(data);
      await file.writeAsString(content);
    } catch (e) {
      debugPrint(
        'VideoLibraryCache: failed to save cache for library $libraryId: $e',
      );
    }
  }

  /// Invalidate (delete) the cache for a specific library.
  /// Call this after files are deleted or moved so the next open
  /// forces a re-scan from disk.
  Future<void> invalidateLibrary(int libraryId) async {
    try {
      final file = await _cacheFile(libraryId);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (e) {
      debugPrint(
        'VideoLibraryCache: failed to invalidate library $libraryId: $e',
      );
    }
  }

  /// Clear all cached library file lists.
  Future<void> clearAll() async {
    try {
      final dir = await _cacheDir;
      if (await dir.exists()) {
        await dir.delete(recursive: true);
        await dir.create(recursive: true);
      }
    } catch (e) {
      debugPrint('VideoLibraryCache: failed to clear cache: $e');
    }
  }

  /// Get the cache directory for stats/cleanup purposes.
  Future<Directory> getCacheDirectory() => _cacheDir;

  /// Get the total number of cached libraries.
  Future<int> getCachedLibraryCount() async {
    try {
      final dir = await _cacheDir;
      if (!await dir.exists()) return 0;
      final files = await dir.list().toList();
      return files
          .whereType<File>()
          .where((f) => f.path.endsWith('.json'))
          .length;
    } catch (_) {
      return 0;
    }
  }
}
