import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:cb_native/cb_native.dart';
import 'package:cb_file_manager/ui/utils/file_type_utils.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common/sqlite_api.dart';

import '../helpers/core/filesystem_utils.dart';
import '../helpers/files/file_type_registry.dart';
import '../models/database/desktop_database_factory.dart';
import '../models/database/sqlite_database_provider.dart';
import '../models/objectbox/video_library.dart';
import '../models/objectbox/video_library_config.dart';
import '../models/objectbox/video_library_file.dart';
import 'media_library_updates.dart';

/// Service class for managing video libraries and their file associations.
class VideoLibraryService {
  static final VideoLibraryService _instance = VideoLibraryService._internal();

  factory VideoLibraryService() => _instance;

  VideoLibraryService._internal();

  final SqliteDatabaseProvider _dbProvider = SqliteDatabaseProvider();

  Future<Database> _getDatabase() async {
    await _dbProvider.initialize();
    return _dbProvider.getDatabase();
  }

  Future<List<VideoLibrary>> getAllLibraries() async {
    try {
      final database = await _getDatabase();
      final rows = await database.query(
        'video_libraries',
        orderBy: 'modified_at DESC, id DESC',
      );
      return rows.map(VideoLibrary.fromDatabaseMap).toList(growable: false);
    } catch (error) {
      debugPrint('Error getting all video libraries: $error');
      return <VideoLibrary>[];
    }
  }

  Future<VideoLibrary?> getLibraryById(int id) async {
    try {
      final database = await _getDatabase();
      final rows = await database.query(
        'video_libraries',
        where: 'id = ?',
        whereArgs: <Object?>[id],
        limit: 1,
      );
      if (rows.isEmpty) {
        return null;
      }
      return VideoLibrary.fromDatabaseMap(rows.first);
    } catch (error) {
      debugPrint('Error getting video library by ID: $error');
      return null;
    }
  }

  Future<VideoLibrary?> createLibrary({
    required String name,
    String? description,
    String? coverImagePath,
    String? colorTheme,
    bool isNsfw = false,
    List<String>? directories,
    VideoLibraryConfig? config,
  }) async {
    try {
      final database = await _getDatabase();
      final existing = await database.query(
        'video_libraries',
        columns: <String>['id'],
        where: 'LOWER(name) = ?',
        whereArgs: <Object?>[name.toLowerCase()],
        limit: 1,
      );
      if (existing.isNotEmpty) {
        throw Exception('Video library with name "$name" already exists');
      }

      final library = VideoLibrary(
        name: name,
        description: description,
        coverImagePath: coverImagePath,
        colorTheme: colorTheme,
        isNsfw: isNsfw,
      );
      final libraryId = await database.insert(
        'video_libraries',
        library.toDatabaseMap(),
      );
      library.id = libraryId;

      final libraryConfig =
          config ??
          VideoLibraryConfig(
            videoLibraryId: libraryId,
            directories: directories?.join(',') ?? '',
          );
      libraryConfig.videoLibraryId = libraryId;
      final configId = await database.insert(
        'video_library_configs',
        libraryConfig.toDatabaseMap(),
      );
      libraryConfig.id = configId;

      MediaLibraryUpdates.notifyChanged();
      return library;
    } catch (error) {
      debugPrint('Error creating video library: $error');
      return null;
    }
  }

  Future<bool> updateLibrary(VideoLibrary library) async {
    try {
      final database = await _getDatabase();
      library.updateModifiedTime();
      await database.update(
        'video_libraries',
        library.toDatabaseMap(),
        where: 'id = ?',
        whereArgs: <Object?>[library.id],
      );
      MediaLibraryUpdates.notifyChanged();
      return true;
    } catch (error) {
      debugPrint('Error updating video library: $error');
      return false;
    }
  }

  Future<bool> deleteLibrary(int libraryId) async {
    try {
      final database = await _getDatabase();
      await database.runAppTransaction((txn) async {
        await txn.delete(
          'video_library_files',
          where: 'video_library_id = ?',
          whereArgs: <Object?>[libraryId],
        );
        await txn.delete(
          'video_library_configs',
          where: 'video_library_id = ?',
          whereArgs: <Object?>[libraryId],
        );
        await txn.delete(
          'video_libraries',
          where: 'id = ?',
          whereArgs: <Object?>[libraryId],
        );
      });
      MediaLibraryUpdates.notifyChanged();
      return true;
    } catch (error) {
      debugPrint('Error deleting video library: $error');
      return false;
    }
  }

  Future<List<String>> getLibraryFiles(int libraryId) async {
    try {
      final config = await getLibraryConfig(libraryId);
      if (config == null) {
        return <String>[];
      }

      final allFiles = <String>{};

      if (config.directoriesList.isNotEmpty) {
        for (final directoryPath in config.directoriesList) {
          final directory = Directory(directoryPath.trim());
          if (!directory.existsSync()) {
            continue;
          }

          final files = await getAllVideos(
            directoryPath,
            recursive: config.includeSubdirectories,
          );
          allFiles.addAll(files.map((file) => file.path));
        }
      }

      final database = await _getDatabase();
      final rows = await database.query(
        'video_library_files',
        where: 'video_library_id = ?',
        whereArgs: <Object?>[libraryId],
      );
      allFiles.addAll(rows.map((row) => row['file_path']).whereType<String>());

      return allFiles.toList(growable: false);
    } catch (error) {
      debugPrint('Error getting library files: $error');
      return <String>[];
    }
  }

  /// Keep the same unique paths as getLibraryFiles, including manual entries.
  Stream<String> streamLibraryFiles(int libraryId) async* {
    final config = await getLibraryConfig(libraryId);
    if (config == null) return;

    final seen = <String>{};
    final roots = config.directoriesList
        .where((root) => root.isNotEmpty)
        .toSet();
    if (roots.isNotEmpty) {
      yield* _streamDirectoryVideos(
        roots,
        config.includeSubdirectories,
      ).where(seen.add);
    }

    // Yield individually-added files from DB
    final database = await _getDatabase();
    final rows = await database.query(
      'video_library_files',
      columns: ['file_path'],
      where: 'video_library_id = ?',
      whereArgs: <Object?>[libraryId],
    );
    for (final row in rows) {
      final filePath = row['file_path'] as String?;
      if (filePath != null && seen.add(filePath)) yield filePath;
    }
  }

  Stream<String> _streamDirectoryVideos(
    Set<String> roots,
    bool recursive,
  ) async* {
    final replies = ReceivePort();
    Isolate? worker;
    try {
      worker = await Isolate.spawn(
        _scanVideoDirectories,
        (replies.sendPort, roots, recursive),
        onError: replies.sendPort,
        onExit: replies.sendPort,
        debugName: 'video-library-scan',
      );
      // `yield*` forwards cancellation even if the worker is waiting on disk.
      yield* replies.takeWhile((message) => message != true).expand<String>((
        message,
      ) {
        if (message case (paths: final List<String> paths)) return paths;
        if (message is List && message.length == 2) {
          throw RemoteError(message[0].toString(), message[1].toString());
        }
        throw StateError('Video library scan stopped unexpectedly');
      });
    } finally {
      replies.close();
      worker?.kill(priority: Isolate.immediate);
    }
  }

  static Future<void> _scanVideoDirectories(
    (SendPort, Set<String>, bool) args,
  ) async {
    final (output, roots, recursive) = args;
    var batch = <String>[];
    Timer? flushTimer;
    void flush() {
      flushTimer?.cancel();
      flushTimer = null;
      if (batch.isEmpty) return;
      output.send((paths: batch));
      batch = <String>[];
    }

    // Native polling can return thousands of records at once. Decode them
    // here and send small batches so the UI can build and process input.
    try {
      for (final root in roots) {
        await for (final path in _streamVideos(root, recursive)) {
          batch.add(path);
          if (batch.length == 64) {
            flush();
          } else {
            flushTimer ??= Timer(const Duration(milliseconds: 32), flush);
          }
        }
      }
    } finally {
      flush();
    }
    Isolate.exit(output, true);
  }

  static Stream<String> _streamVideos(String root, bool recursive) async* {
    final batches = StreamController<List<NativeWalkEntry>>();
    var nativeAvailable = false;
    Future<void> scan() async {
      try {
        final result = await NativeFs.walk(
          roots: [root],
          recursive: recursive,
          skipDotNames: true,
          followLinks: true,
          extensionMode: NativeExtensionMode.lastDot,
          extensions: FileTypeRegistry.getExtensionsForCategory(
            FileCategory.video,
          ),
          shouldContinue: () => batches.hasListener,
          onEntries: batches.add,
        );
        nativeAvailable = result != null;
      } on NativeJobException {
        // Retry with Dart. The caller deduplicates any partial native output.
      } catch (error, stack) {
        batches.addError(error, stack);
      } finally {
        await batches.close();
      }
    }

    batches.onListen = scan;
    yield* batches.stream.expand((batch) => batch.map((entry) => entry.path));
    if (nativeAvailable) return;

    final entries = Directory(root)
        .list(recursive: recursive)
        .handleError((_) {}, test: (error) => error is FileSystemException);
    await for (final entry in entries) {
      if (entry is File &&
          !path.basename(entry.path).startsWith('.') &&
          FileTypeUtils.isVideoFile(entry.path)) {
        yield entry.absolute.path;
      }
    }
  }

  Future<bool> addFileToLibrary(
    int libraryId,
    String filePath, {
    String? caption,
  }) async {
    try {
      final database = await _getDatabase();
      final existing = await database.query(
        'video_library_files',
        columns: <String>['id'],
        where: 'video_library_id = ? AND file_path = ?',
        whereArgs: <Object?>[libraryId, filePath],
        limit: 1,
      );
      if (existing.isNotEmpty) {
        return true;
      }

      final nextOrderIndex =
          sqflite.Sqflite.firstIntValue(
            await database.rawQuery(
              '''
              SELECT MAX(order_index)
              FROM video_library_files
              WHERE video_library_id = ?
              ''',
              <Object?>[libraryId],
            ),
          ) ??
          -1;

      final libraryFile = VideoLibraryFile(
        videoLibraryId: libraryId,
        filePath: filePath,
        caption: caption,
        orderIndex: nextOrderIndex + 1,
      );
      await database.insert('video_library_files', libraryFile.toDatabaseMap());

      final library = await getLibraryById(libraryId);
      if (library != null) {
        await updateLibrary(library);
      }
      return true;
    } catch (error) {
      debugPrint('Error adding file to library: $error');
      return false;
    }
  }

  Future<bool> removeFileFromLibrary(int libraryId, String filePath) async {
    try {
      final database = await _getDatabase();
      final deleted = await database.delete(
        'video_library_files',
        where: 'video_library_id = ? AND file_path = ?',
        whereArgs: <Object?>[libraryId, filePath],
      );
      if (deleted == 0) {
        return false;
      }

      final library = await getLibraryById(libraryId);
      if (library != null) {
        await updateLibrary(library);
      }
      return true;
    } catch (error) {
      debugPrint('Error removing file from library: $error');
      return false;
    }
  }

  Future<VideoLibraryConfig?> getLibraryConfig(int libraryId) async {
    try {
      final database = await _getDatabase();
      final rows = await database.query(
        'video_library_configs',
        where: 'video_library_id = ?',
        whereArgs: <Object?>[libraryId],
        limit: 1,
      );
      if (rows.isEmpty) {
        return null;
      }
      return VideoLibraryConfig.fromDatabaseMap(rows.first);
    } catch (error) {
      debugPrint('Error getting library config: $error');
      return null;
    }
  }

  /// Saves the library's settings.
  ///
  /// The stored scan statistics are kept, because [config] may have been loaded
  /// before the last scan. [updateCachedLibraryVideoCount] writes those.
  Future<bool> updateLibraryConfig(VideoLibraryConfig config) async {
    try {
      final database = await _getDatabase();
      final settings = config.toDatabaseMap()
        ..remove('id')
        ..remove('last_scan_time')
        ..remove('file_count');
      final updated = await database.update(
        'video_library_configs',
        settings,
        where: 'video_library_id = ?',
        whereArgs: <Object?>[config.videoLibraryId],
      );
      if (updated == 0) {
        await database.insert('video_library_configs', config.toDatabaseMap());
      }
      MediaLibraryUpdates.notifyChanged();
      return true;
    } catch (error) {
      debugPrint('Error updating library config: $error');
      return false;
    }
  }

  Future<bool> addDirectoryToLibrary(
    int libraryId,
    String directoryPath,
  ) async {
    try {
      final config = await getLibraryConfig(libraryId);
      if (config == null) {
        return false;
      }

      final directories = config.directoriesList;
      if (!directories.contains(directoryPath)) {
        directories.add(directoryPath);
        config.directoriesList = directories;
        return await updateLibraryConfig(config);
      }
      MediaLibraryUpdates.notifyChanged();
      return true;
    } catch (error) {
      debugPrint('Error adding directory to library: $error');
      return false;
    }
  }

  Future<bool> removeDirectoryFromLibrary(
    int libraryId,
    String directoryPath,
  ) async {
    try {
      final config = await getLibraryConfig(libraryId);
      if (config == null) {
        return false;
      }

      final directories = config.directoriesList;
      directories.remove(directoryPath);
      config.directoriesList = directories;
      return await updateLibraryConfig(config);
    } catch (error) {
      debugPrint('Error removing directory from library: $error');
      return false;
    }
  }

  Future<void> refreshLibrary(int libraryId) async {
    final files = await getLibraryFiles(libraryId);
    await updateCachedLibraryVideoCount(libraryId, files.length);
  }

  /// Updates the cached file count without rescanning the filesystem.
  ///
  /// Writes only the scan statistics: the user may have changed the library's
  /// settings while its videos were being counted.
  Future<void> updateCachedLibraryVideoCount(int libraryId, int count) async {
    try {
      final database = await _getDatabase();
      final updated = await database.update(
        'video_library_configs',
        <String, Object?>{
          'last_scan_time': DateTime.now().millisecondsSinceEpoch,
          'file_count': count,
        },
        where: 'video_library_id = ?',
        whereArgs: <Object?>[libraryId],
      );
      if (updated > 0) MediaLibraryUpdates.notifyChanged();
    } catch (error) {
      debugPrint('Error updating cached library video count: $error');
    }
  }

  /// Fast cached counts from DB — no filesystem scan, returns instantly.
  /// Uses the `file_count` column from `video_library_configs` that is
  /// updated whenever a library is scanned via [refreshLibrary].
  /// Returns a map of libraryId -> cached fileCount.
  Future<Map<int, int>> getCachedLibraryVideoCounts(
    List<VideoLibrary> libraries,
  ) async {
    if (libraries.isEmpty) return <int, int>{};
    try {
      final database = await _getDatabase();
      final ids = libraries.map((l) => l.id).toList(growable: false);
      final placeholders = List.filled(ids.length, '?').join(',');
      final rows = await database.rawQuery(
        'SELECT video_library_id, file_count FROM video_library_configs '
        'WHERE video_library_id IN ($placeholders)',
        ids,
      );
      final result = <int, int>{};
      for (final row in rows) {
        final libId = row['video_library_id'] as int?;
        final count = row['file_count'] as int? ?? 0;
        if (libId != null) {
          result[libId] = count;
        }
      }
      // Fill in zeros for libraries with no config row
      for (final lib in libraries) {
        result.putIfAbsent(lib.id, () => 0);
      }
      return result;
    } catch (error) {
      debugPrint('Error getting cached library video counts: $error');
      return {for (final lib in libraries) lib.id: 0};
    }
  }

  /// Returns libraries whose cached counts are missing or stale.
  Future<List<VideoLibrary>> getLibrariesNeedingCountRefresh(
    List<VideoLibrary> libraries, {
    Duration maxAge = const Duration(hours: 12),
  }) async {
    if (libraries.isEmpty) return <VideoLibrary>[];
    try {
      final database = await _getDatabase();
      final ids = libraries.map((l) => l.id).toList(growable: false);
      final placeholders = List.filled(ids.length, '?').join(',');
      final rows = await database.rawQuery(
        'SELECT video_library_id, last_scan_time FROM video_library_configs '
        'WHERE video_library_id IN ($placeholders)',
        ids,
      );

      final lastScanByLibrary = <int, DateTime?>{};
      for (final row in rows) {
        final libId = row['video_library_id'] as int?;
        final lastScanMillis = row['last_scan_time'] as int?;
        if (libId != null) {
          lastScanByLibrary[libId] = lastScanMillis == null
              ? null
              : DateTime.fromMillisecondsSinceEpoch(lastScanMillis);
        }
      }

      final staleBefore = DateTime.now().subtract(maxAge);
      return libraries
          .where((library) {
            final lastScan = lastScanByLibrary[library.id];
            return lastScan == null || lastScan.isBefore(staleBefore);
          })
          .toList(growable: false);
    } catch (error) {
      debugPrint('Error checking stale library video counts: $error');
      return libraries;
    }
  }
}
