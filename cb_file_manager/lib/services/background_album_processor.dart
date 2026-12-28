import 'dart:async';
import 'dart:io';
import 'package:cb_file_manager/ui/utils/file_type_utils.dart';
import 'package:path/path.dart' as path;
import 'album_file_scanner.dart';
import '../utils/app_logger.dart';

class BackgroundAlbumProcessor {
  static BackgroundAlbumProcessor? _instance;
  static BackgroundAlbumProcessor get instance =>
      _instance ??= BackgroundAlbumProcessor._();

  BackgroundAlbumProcessor._();

  /// The folders monitored for each album. Albums can share a folder.
  final Map<int, Set<String>> _albumDirectories = {};
  final Map<String, StreamSubscription> _watchers = {};
  final Map<String, Timer> _debounceTimers = {};

  /// Start monitoring directories
  Future<void> startMonitoring() async {
    AppLogger.info('Background album processor started');
  }

  /// Stop all monitoring
  Future<void> stopMonitoring() async {
    _albumDirectories.clear();
    await _syncWatchers();

    for (final timer in _debounceTimers.values) {
      timer.cancel();
    }
    _debounceTimers.clear();
  }

  /// Watches exactly the folders that at least one album uses.
  Future<void> _syncWatchers() async {
    for (final dirPath in _watchers.keys.toList()) {
      if (!_isMonitored(dirPath)) await _watchers.remove(dirPath)?.cancel();
    }

    final directories = {
      for (final directories in _albumDirectories.values) ...directories,
    };
    for (final dirPath in directories) {
      final dir = Directory(dirPath);
      if (_watchers.containsKey(dirPath) || !await dir.exists()) continue;
      // Another call may have changed the folders during the check above.
      if (_watchers.containsKey(dirPath) || !_isMonitored(dirPath)) continue;

      try {
        _watchers[dirPath] = dir
            .watch(recursive: true)
            .listen(
              (event) => _handleFileSystemEvent(dirPath, event),
              onError: (error) =>
                  AppLogger.error('Error watching $dirPath', error: error),
              onDone: () => _watchers.remove(dirPath),
            );
      } on FileSystemException catch (error) {
        AppLogger.error('Cannot watch $dirPath', error: error);
      }
    }
  }

  bool _isMonitored(String dirPath) => _albumDirectories.values.any(
    (directories) => directories.contains(dirPath),
  );

  /// Handle file system events
  void _handleFileSystemEvent(String dirPath, FileSystemEvent event) {
    if (event.type == FileSystemEvent.create ||
        event.type == FileSystemEvent.modify) {
      // Debounce to avoid processing too many events
      final key = '${dirPath}_${event.path}';
      _debounceTimers[key]?.cancel();
      _debounceTimers[key] = Timer(const Duration(milliseconds: 500), () {
        if (_isMediaFile(event.path)) {
          _clearAlbumCaches(dirPath, event.path);
        }
        _debounceTimers.remove(key);
      });
    }
  }

  /// Check if file is a media file
  bool _isMediaFile(String filePath) {
    return FileTypeUtils.isMediaFile(filePath);
  }

  /// Clears the cache of every album that uses [dirPath], so the new file
  /// appears in the next scan.
  void _clearAlbumCaches(String dirPath, String filePath) {
    for (final MapEntry(key: albumId, value: directories)
        in _albumDirectories.entries) {
      if (!directories.contains(dirPath)) continue;
      AlbumFileScanner.instance.clearCache(albumId);
      AppLogger.debug(
        'New file detected in album $albumId: ${path.basename(filePath)}',
      );
    }
  }

  /// Monitors [directories] for an album, in place of its previous ones.
  Future<void> monitorAlbum(int albumId, List<String> directories) async {
    _albumDirectories[albumId] = directories.toSet();
    await _syncWatchers();
  }

  /// Stops monitoring an album. Folders that other albums use stay watched.
  Future<void> removeAlbumFromMonitoring(int albumId) async {
    _albumDirectories.remove(albumId);
    await _syncWatchers();
  }
}
