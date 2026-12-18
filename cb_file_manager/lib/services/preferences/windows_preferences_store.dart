import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

/// Legacy `SharedPreferences` store for Windows.
///
/// Settings live in `Documents\CBFileHub_v2\shared_preferences.json`, next to
/// the SQLite database, instead of the stock plugin's
/// `%APPDATA%\com.cb\CB File Hub\shared_preferences.json`. The first run that
/// finds no file there copies the AppData file over (see [_migrateIfMissing]);
/// the AppData copy is left in place for older builds.
///
/// The stock store writes its cached copy of the whole file on every change.
/// Each app window and the hidden torrent options window is a separate
/// process, so a write from one of them silently reverted settings another
/// process saved after it started (for example the torrent page size). This
/// store re-reads the file under a cross-process lock before every change and
/// writes back only that change.
///
/// Writes go to a temporary file that then replaces the settings file, so a
/// failed write (for example on a full disk) keeps the previous settings
/// instead of leaving an empty file that reads as a fresh install.
class WindowsPreferencesStore extends SharedPreferencesStorePlatform {
  /// [file] overrides where settings are stored. [legacyFiles] lists older
  /// settings files to migrate from, most recent first; it defaults to the
  /// AppData locations only when [file] is not overridden.
  WindowsPreferencesStore({
    Future<File> Function()? file,
    Future<List<File>> Function()? legacyFiles,
  }) : _resolveFile = file ?? _defaultFile,
       _resolveLegacyFiles =
           legacyFiles ?? (file == null ? _defaultLegacyFiles : _noFiles);

  static const _prefix = 'flutter.';
  static const _fileName = 'shared_preferences.json';

  final Future<File> Function() _resolveFile;
  final Future<List<File>> Function() _resolveLegacyFiles;
  Future<File>? _file;
  bool _migrationChecked = false;
  Future<void> _queue = Future<void>.value();
  Map<String, Object> _cache = {};
  FileStat? _cacheStat;

  static Future<File> _defaultFile() async => File(
    p.join(
      (await getApplicationDocumentsDirectory()).path,
      'CBFileHub_v2',
      _fileName,
    ),
  );

  /// Where earlier builds kept settings: the current product folder, then the
  /// folder used before the app was renamed from `cb_file_manager`.
  static Future<List<File>> _defaultLegacyFiles() async {
    final support = (await getApplicationSupportDirectory()).path;
    return [
      File(p.join(support, _fileName)),
      File(p.join(p.dirname(support), 'cb_file_manager', _fileName)),
    ];
  }

  static Future<List<File>> _noFiles() async => const [];

  @override
  Future<Map<String, Object>> getAll() => getAllWithParameters(
    GetAllParameters(filter: PreferencesFilter(prefix: _prefix)),
  );

  @override
  Future<Map<String, Object>> getAllWithPrefix(String prefix) =>
      getAllWithParameters(
        GetAllParameters(filter: PreferencesFilter(prefix: prefix)),
      );

  @override
  Future<Map<String, Object>> getAllWithParameters(
    GetAllParameters parameters,
  ) async {
    Map<String, Object> values;
    try {
      values = await _transaction();
    } catch (e) {
      debugPrint('Error reading preferences: $e');
      values = _cache;
    }
    final filter = parameters.filter;
    return Map<String, Object>.of(values)..removeWhere(
      (key, _) =>
          !key.startsWith(filter.prefix) ||
          !(filter.allowList?.contains(key) ?? true),
    );
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) =>
      _change((values) => values[key] = value);

  @override
  Future<bool> remove(String key) => _change((values) => values.remove(key));

  @override
  Future<bool> clear() => clearWithParameters(
    ClearParameters(filter: PreferencesFilter(prefix: _prefix)),
  );

  @override
  Future<bool> clearWithPrefix(String prefix) => clearWithParameters(
    ClearParameters(filter: PreferencesFilter(prefix: prefix)),
  );

  @override
  Future<bool> clearWithParameters(ClearParameters parameters) {
    final filter = parameters.filter;
    return _change(
      (values) => values.removeWhere(
        (key, _) =>
            key.startsWith(filter.prefix) &&
            (filter.allowList?.contains(key) ?? true),
      ),
    );
  }

  Future<bool> _change(void Function(Map<String, Object> values) change) async {
    try {
      await _transaction(change);
      return true;
    } catch (e) {
      debugPrint('Error saving preferences to disk: $e');
      return false;
    }
  }

  /// Runs one read (and optional change) at a time in this process, and
  /// under an exclusive file lock across processes.
  Future<Map<String, Object>> _transaction([
    void Function(Map<String, Object> values)? change,
  ]) {
    final result = _queue.then((_) => _locked(change));
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<Map<String, Object>> _locked(
    void Function(Map<String, Object> values)? change,
  ) async {
    final file = await (_file ??= _resolveFile());
    await file.parent.create(recursive: true);
    final lock = await File('${file.path}.lock').open(mode: FileMode.append);
    try {
      await lock.lock(FileLock.blockingExclusive);
      // Under the lock, so two processes starting together cannot both
      // migrate, or create the file with one key before the other migrates.
      if (!_migrationChecked) {
        await _migrateIfMissing(file);
        _migrationChecked = true;
      }
      final values = await _read(file);
      if (change == null) return values;
      change(values);
      try {
        await _writeAtomically(file, jsonEncode(values));
        _cacheStat = await file.stat();
      } catch (_) {
        // The cache no longer matches the file; read it again next time.
        _cacheStat = null;
        rethrow;
      }
      return values;
    } finally {
      // Closing the handle releases the lock.
      await lock.close();
    }
  }

  /// Copies the newest readable legacy settings file to [file] when [file]
  /// does not exist yet. Legacy files are left untouched.
  ///
  /// A failed copy throws, so no write can create [file] with only its own
  /// key and make the next run skip the migration.
  Future<void> _migrateIfMissing(File file) async {
    if (await file.exists()) return;
    for (final legacy in await _resolveLegacyFiles()) {
      final Map<String, Object>? values;
      try {
        values = await _decode(legacy);
      } catch (e) {
        debugPrint('Skipping unreadable legacy preferences ${legacy.path}: $e');
        continue;
      }
      if (values == null || values.isEmpty) continue;
      await _writeAtomically(file, jsonEncode(values));
      debugPrint('Migrated preferences from ${legacy.path} to ${file.path}');
      return;
    }
  }

  /// The file's current contents, reusing the cache while the file is
  /// unchanged since this store last read or wrote it.
  Future<Map<String, Object>> _read(File file) async {
    final stat = await file.stat();
    final known = _cacheStat;
    if (known != null &&
        known.type == stat.type &&
        known.modified == stat.modified &&
        known.size == stat.size) {
      return _cache;
    }
    Map<String, Object> values;
    try {
      values = await _decode(file) ?? <String, Object>{};
    } on FormatException catch (e) {
      // Without this, every later write would fail on the same parse error.
      // Keep the bad file for inspection and start from empty settings.
      final aside =
          '${file.path}.corrupt-${DateTime.now().millisecondsSinceEpoch}';
      debugPrint('Preferences file is corrupt ($e); moved to $aside');
      await file.rename(aside);
      values = <String, Object>{};
    }
    _cache = Map<String, Object>.of(values);
    _cacheStat = await file.stat();
    return _cache;
  }

  /// The settings in [file]: null when it does not exist, empty when it is
  /// empty. Throws [FormatException] when it is not a JSON object.
  static Future<Map<String, Object>?> _decode(File file) async {
    if (!await file.exists()) return null;
    final text = utf8.decode(await file.readAsBytes());
    if (text.trim().isEmpty) return <String, Object>{};
    final data = jsonDecode(text);
    if (data is! Map) {
      throw const FormatException('Preferences file is not a JSON object');
    }
    return {
      for (final entry in data.entries)
        if (entry.value != null) entry.key as String: entry.value as Object,
    };
  }

  /// Writes [contents] beside [file], then moves it over [file], so [file]
  /// holds either the old or the new settings, never a partial write.
  static Future<void> _writeAtomically(File file, String contents) async {
    final temp = File('${file.path}.tmp');
    try {
      await temp.writeAsString(contents, flush: true);
      for (var attempt = 1; ; attempt++) {
        try {
          // Replaces an existing file on Windows (MoveFileEx).
          await temp.rename(file.path);
          return;
        } on FileSystemException {
          // A virus scanner or indexer may briefly hold the target open.
          if (attempt >= 5) rethrow;
          await Future<void>.delayed(Duration(milliseconds: 40 * attempt));
        }
      }
    } catch (_) {
      try {
        if (await temp.exists()) await temp.delete();
      } catch (_) {}
      rethrow;
    }
  }
}
