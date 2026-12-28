/*
 This code is used to extend dart:io library, 
 to add extra functionality to avoid repeating code
*/

// dart
import 'dart:io';
import 'package:cb_file_manager/services/drive/drive_info.dart';

// packages
import 'package:path/path.dart' as path;

// project
import 'package:cb_file_manager/helpers/files/archive_path_utils.dart';

/// Extension methods for Directory objects
extension DirectoryExtension on Directory {
  /// Get the basename of the directory (last part of the path)
  String basename() {
    return ArchivePathUtils.entryDisplayName(this.path) ??
        path.basename(this.path);
  }

  /// Get the parent directory path
  String parent() {
    return path.dirname(this.path);
  }

  /// Count files in the directory (non-recursive)
  Future<int> fileCount() async {
    try {
      final files = await list().where((entity) => entity is File).toList();
      return files.length;
    } catch (e) {
      return 0;
    }
  }
}

/// Extension methods for FileSystemEntity objects
extension FileSystemEntityExtension on FileSystemEntity {
  /// Get the basename of the entity (last part of the path)
  String basename() {
    return ArchivePathUtils.entryDisplayName(this.path) ??
        this.path.split(Platform.isWindows ? r'\' : '/').last;
  }

  /// Check if the entity is a file
  Future<bool> isFile() async {
    return await FileSystemEntity.isFile(this.path);
  }
}

/// Extension method to store and retrieve properties on Directory objects
extension DirectoryProperties on Directory {
  // A static map to store properties for directories - using path as a key
  static final Map<String, Map<String, dynamic>> _properties = {};

  // Set a property on a directory
  void setProperty(String key, dynamic value) {
    if (!_properties.containsKey(this.path)) {
      _properties[this.path] = {};
    }
    _properties[this.path]![key] = value;
  }

  // Get a property from a directory
  dynamic getProperty(String key, {dynamic defaultValue}) {
    if (_properties.containsKey(this.path) &&
        _properties[this.path]!.containsKey(key)) {
      return _properties[this.path]![key];
    }
    return defaultValue;
  }

  // Check if a directory requires admin privileges
  bool get requiresAdmin => getProperty('requiresAdmin', defaultValue: false);

  /// The volume's own name, when this directory is a volume root on macOS.
  String? get volumeLabel => getProperty('volumeLabel') as String?;

  /// What kind of disk this volume root is on macOS.
  DriveKind? get volumeKind => getProperty('volumeKind') as DriveKind?;

  /// Typed metadata shared by Browse and the drawer's directory-based API.
  DriveInfo? get driveInfo => getProperty('driveInfo') as DriveInfo?;
}

extension DriveDirectoryPresentation on DriveInfo {
  Directory toStorageDirectory() => Directory(this.path)
    ..setProperty('driveInfo', this)
    ..setProperty('requiresAdmin', requiresAdmin)
    ..setProperty('volumeLabel', displayName)
    ..setProperty('volumeKind', kind);
}
