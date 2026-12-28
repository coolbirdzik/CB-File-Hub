import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'package:cb_file_manager/helpers/files/file_type_registry.dart';
import 'package:cb_native/cb_native.dart';
import 'package:path/path.dart' as path;
import '../models/objectbox/album.dart';
import '../models/objectbox/album_config.dart';

class AlbumFileScanner {
  static AlbumFileScanner? _instance;
  static AlbumFileScanner get instance => _instance ??= AlbumFileScanner._();

  AlbumFileScanner._();

  final Map<int, List<FileInfo>> _cachedFiles = {};
  final Map<int, int> _cachedImageCounts = {};
  final Map<int, DateTime> _lastScanTime = {};

  /// Clearing an album's cache drops its token, so a scan that started earlier
  /// can tell that its result is outdated and must not be cached.
  final Map<int, Object> _cacheTokens = {};

  /// Counts every matching image in the configured source directories.
  ///
  /// [scanAlbumFiles] intentionally stops at [AlbumConfig.maxFileCount] so a
  /// very large source cannot fill memory. That limit must not be presented as
  /// the album's total, so the lightweight counter walks the complete source
  /// without reading file metadata or retaining every path.
  Future<int> countAlbumImages(Album album, AlbumConfig config) async {
    final lastScan = _lastScanTime[album.id];
    if (lastScan != null &&
        DateTime.now().difference(lastScan).inMinutes < 5 &&
        _cachedImageCounts.containsKey(album.id)) {
      return _cachedImageCounts[album.id]!;
    }

    final token = _cacheTokens.putIfAbsent(album.id, Object.new);
    final count = await _countImages(config);
    if (identical(_cacheTokens[album.id], token)) {
      _cachedImageCounts[album.id] = count;
      _lastScanTime[album.id] = DateTime.now();
    }
    return count;
  }

  Future<int> _countImages(AlbumConfig config) async {
    final extensions = config.fileExtensionsList
        .map((extension) => extension.toLowerCase())
        .toSet();
    final excludePatterns = config.excludePatternsList
        .where((pattern) => pattern.isNotEmpty)
        .map((pattern) {
          try {
            return RegExp(pattern, caseSensitive: false);
          } catch (_) {
            return null;
          }
        })
        .whereType<RegExp>()
        .toList(growable: false);

    final imageExtensions = FileTypeRegistry.getExtensionsForCategory(
      FileCategory.image,
    );
    final native = await NativeFs.countFiles(
      roots: config.directoriesList,
      recursive: config.includeSubdirectories,
      extensionMode: NativeExtensionMode.path,
      extensions: extensions.isEmpty
          ? imageExtensions
          : imageExtensions.where(extensions.contains),
      excludeNameRegexes: _validPatterns(config.excludePatternsList),
    );
    if (native != null) return native;

    var count = 0;
    for (final dirPath in config.directoriesList) {
      final directory = Directory(dirPath);
      if (!await directory.exists()) continue;
      try {
        await for (final entity in directory.list(
          recursive: config.includeSubdirectories,
          followLinks: false,
        )) {
          if (entity is! File) continue;
          final fileName = path.basename(entity.path);
          final extension = path.extension(entity.path).toLowerCase();
          if (!_isImageFile(extension)) continue;
          if (extensions.isNotEmpty && !extensions.contains(extension)) {
            continue;
          }
          if (excludePatterns.any((pattern) => pattern.hasMatch(fileName))) {
            continue;
          }
          count++;
        }
      } on FileSystemException {
        // A source may contain an inaccessible child. Match the main scanner's
        // best-effort behavior and continue counting the remaining roots.
      }
    }

    return count;
  }

  /// Scan album directories and return file list based on config
  Future<List<FileInfo>> scanAlbumFiles(Album album, AlbumConfig config) async {
    // Check cache first
    final lastScan = _lastScanTime[album.id];
    if (lastScan != null &&
        DateTime.now().difference(lastScan).inMinutes < 5 &&
        _cachedFiles.containsKey(album.id)) {
      return _cachedFiles[album.id]!;
    }

    final token = _cacheTokens.putIfAbsent(album.id, Object.new);
    final files = await _scanFiles(album, config);
    if (identical(_cacheTokens[album.id], token)) {
      _cachedFiles[album.id] = files;
      _lastScanTime[album.id] = DateTime.now();
    }
    return files;
  }

  Future<List<FileInfo>> _scanFiles(Album album, AlbumConfig config) async {
    final native = await _scanNatively(config);
    if (native != null) return native;

    // Scan in background if many directories
    return config.directoriesList.length > 3
        ? _scanInBackground(album, config)
        : _scanDirectly(config);
  }

  /// Patterns Dart's RegExp accepts; the Dart scanner skips the others.
  static List<String> _validPatterns(List<String> patterns) => [
    for (final pattern in patterns)
      if (pattern.isNotEmpty && _compiles(pattern)) pattern,
  ];

  static bool _compiles(String pattern) {
    try {
      RegExp(pattern, caseSensitive: false);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// The Dart scan's result from Rust threads (package:cb_native), which
  /// filter and stat the files without an isolate. Null when the library is
  /// unavailable or an exclude pattern is not valid Rust regex syntax.
  Future<List<FileInfo>?> _scanNatively(AlbumConfig config) async {
    // The Dart loop adds a file before checking the limit.
    final limit = config.maxFileCount > 0 ? config.maxFileCount : 1;
    final extensions = config.fileExtensionsList;
    final entries = await NativeFs.walk(
      roots: config.directoriesList,
      recursive: config.includeSubdirectories,
      stats: true,
      extensionMode: extensions.isEmpty
          ? NativeExtensionMode.none
          : NativeExtensionMode.path,
      extensions: extensions,
      excludeNameRegexes: _validPatterns(config.excludePatternsList),
      maxResults: limit,
    );
    if (entries == null) return null;
    final files = <FileInfo>[
      for (final entry in entries.take(limit))
        FileInfo(
          path: entry.path,
          name: path.basename(entry.path),
          size: entry.size,
          modifiedTime: DateTime.fromMillisecondsSinceEpoch(entry.modifiedMs),
          isImage: _isImageFile(path.extension(entry.path).toLowerCase()),
          isVideo: _isVideoFile(path.extension(entry.path).toLowerCase()),
        ),
    ];
    _sortFiles(files, config.sortBy, config.sortAscending);
    return files;
  }

  /// Scan files directly in main thread (for small albums)
  Future<List<FileInfo>> _scanDirectly(AlbumConfig config) async {
    final files = <FileInfo>[];
    final directories = config.directoriesList;
    final extensions = config.fileExtensionsList;
    final excludePatterns = config.excludePatternsList;

    for (final dirPath in directories) {
      final dir = Directory(dirPath);
      if (!await dir.exists()) continue;

      await for (final entity in dir.list(
        recursive: config.includeSubdirectories,
        followLinks: false,
      )) {
        if (entity is File) {
          final fileInfo = await _processFile(
            entity,
            extensions,
            excludePatterns,
          );
          if (fileInfo != null) {
            files.add(fileInfo);

            // Limit file count
            if (files.length >= config.maxFileCount) break;
          }
        }
      }

      if (files.length >= config.maxFileCount) break;
    }

    // Sort files
    _sortFiles(files, config.sortBy, config.sortAscending);

    return files;
  }

  /// Scan files in background isolate (for large albums)
  Future<List<FileInfo>> _scanInBackground(
    Album album,
    AlbumConfig config,
  ) async {
    final receivePort = ReceivePort();

    await Isolate.spawn(_backgroundScanner, {
      'sendPort': receivePort.sendPort,
      'albumId': album.id,
      'directories': config.directoriesList,
      'extensions': config.fileExtensionsList,
      'excludePatterns': config.excludePatternsList,
      'includeSubdirectories': config.includeSubdirectories,
      'maxFileCount': config.maxFileCount,
      'sortBy': config.sortBy,
      'sortAscending': config.sortAscending,
    });

    final result = await receivePort.first as Map<String, dynamic>;

    if (result['success'] == true) {
      final filesData = result['files'] as List<Map<String, dynamic>>;
      return filesData.map((data) => FileInfo.fromMap(data)).toList();
    } else {
      throw Exception('Background scan failed: ${result['error']}');
    }
  }

  /// Background isolate scanner
  static void _backgroundScanner(Map<String, dynamic> params) async {
    final sendPort = params['sendPort'] as SendPort;

    try {
      final directories = params['directories'] as List<String>;
      final extensions = params['extensions'] as List<String>;
      final excludePatterns = params['excludePatterns'] as List<String>;
      final includeSubdirectories = params['includeSubdirectories'] as bool;
      final maxFileCount = params['maxFileCount'] as int;
      final sortBy = params['sortBy'] as String;
      final sortAscending = params['sortAscending'] as bool;

      final files = <FileInfo>[];

      for (final dirPath in directories) {
        final dir = Directory(dirPath);
        if (!await dir.exists()) continue;

        await for (final entity in dir.list(
          recursive: includeSubdirectories,
          followLinks: false,
        )) {
          if (entity is File) {
            final fileInfo = await _processFileStatic(
              entity,
              extensions,
              excludePatterns,
            );
            if (fileInfo != null) {
              files.add(fileInfo);

              if (files.length >= maxFileCount) break;
            }
          }
        }

        if (files.length >= maxFileCount) break;
      }

      // Sort files
      _sortFilesStatic(files, sortBy, sortAscending);

      sendPort.send({
        'success': true,
        'files': files.map((f) => f.toMap()).toList(),
      });
    } catch (e) {
      sendPort.send({'success': false, 'error': e.toString()});
    }
  }

  /// Process a single file
  Future<FileInfo?> _processFile(
    File file,
    List<String> extensions,
    List<String> excludePatterns,
  ) async {
    return await _processFileStatic(file, extensions, excludePatterns);
  }

  /// Static version for isolate
  static Future<FileInfo?> _processFileStatic(
    File file,
    List<String> extensions,
    List<String> excludePatterns,
  ) async {
    final fileName = path.basename(file.path);
    final extension = path.extension(file.path).toLowerCase();

    // Check extension
    if (extensions.isNotEmpty && !extensions.contains(extension)) {
      return null;
    }

    // Check exclude patterns
    for (final pattern in excludePatterns) {
      if (pattern.isNotEmpty) {
        try {
          final regex = RegExp(pattern, caseSensitive: false);
          if (regex.hasMatch(fileName)) {
            return null;
          }
        } catch (e) {
          // Invalid regex, skip
        }
      }
    }

    try {
      final stat = await file.stat();
      return FileInfo(
        path: file.path,
        name: fileName,
        size: stat.size,
        modifiedTime: stat.modified,
        isImage: _isImageFile(extension),
        isVideo: _isVideoFile(extension),
      );
    } catch (e) {
      return null;
    }
  }

  /// Sort files based on criteria
  void _sortFiles(List<FileInfo> files, String sortBy, bool ascending) {
    _sortFilesStatic(files, sortBy, ascending);
  }

  /// Static version for isolate
  static void _sortFilesStatic(
    List<FileInfo> files,
    String sortBy,
    bool ascending,
  ) {
    switch (sortBy) {
      case 'name':
        files.sort(
          (a, b) =>
              ascending ? a.name.compareTo(b.name) : b.name.compareTo(a.name),
        );
        break;
      case 'date':
        files.sort(
          (a, b) => ascending
              ? a.modifiedTime.compareTo(b.modifiedTime)
              : b.modifiedTime.compareTo(a.modifiedTime),
        );
        break;
      case 'size':
        files.sort(
          (a, b) =>
              ascending ? a.size.compareTo(b.size) : b.size.compareTo(a.size),
        );
        break;
    }
  }

  /// Check if file is image
  static bool _isImageFile(String extension) {
    return FileTypeRegistry.isCategory(extension, FileCategory.image);
  }

  /// Check if file is video
  static bool _isVideoFile(String extension) {
    return FileTypeRegistry.isCategory(extension, FileCategory.video);
  }

  /// Clear cache for album
  void clearCache(int albumId) {
    _cachedFiles.remove(albumId);
    _cachedImageCounts.remove(albumId);
    _lastScanTime.remove(albumId);
    _cacheTokens.remove(albumId);
  }

  /// Clear all cache
  void clearAllCache() {
    _cachedFiles.clear();
    _cachedImageCounts.clear();
    _lastScanTime.clear();
    _cacheTokens.clear();
  }
}

class FileInfo {
  final String path;
  final String name;
  final int size;
  final DateTime modifiedTime;
  final bool isImage;
  final bool isVideo;

  FileInfo({
    required this.path,
    required this.name,
    required this.size,
    required this.modifiedTime,
    required this.isImage,
    required this.isVideo,
  });

  Map<String, dynamic> toMap() {
    return {
      'path': path,
      'name': name,
      'size': size,
      'modifiedTime': modifiedTime.millisecondsSinceEpoch,
      'isImage': isImage,
      'isVideo': isVideo,
    };
  }

  factory FileInfo.fromMap(Map<String, dynamic> map) {
    return FileInfo(
      path: map['path'],
      name: map['name'],
      size: map['size'],
      modifiedTime: DateTime.fromMillisecondsSinceEpoch(map['modifiedTime']),
      isImage: map['isImage'],
      isVideo: map['isVideo'],
    );
  }
}
