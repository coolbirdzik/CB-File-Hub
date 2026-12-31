import 'package:sqflite_common/sqlite_api.dart';
import 'dart:convert';
import 'dart:math' show max;
import 'package:path/path.dart' as p;

import '../../helpers/core/text_utils.dart';
import '../../models/database/desktop_database_factory.dart';
import '../../ui/screens/folder_list/folder_list_state.dart';

import 'torrent_entry.dart';
import 'torrent_sort.dart';
import 'torrent_metainfo.dart';
import 'magnet_link.dart';
import 'qbittorrent_resume.dart';

/// The index lives in the app database; metainfo and payloads may live on any
/// user-selected volume. List queries fetch a caller-requested range.
class TorrentRepository {
  static const schemaVersion = 7;
  static const _additionalColumns = {
    'upload_speed': 'INTEGER NOT NULL DEFAULT 0',
    'uploaded_bytes': 'INTEGER',
    'seeders': 'INTEGER',
    'connections': 'INTEGER',
    'trackers': 'TEXT',
    'comment': 'TEXT',
    'created_by': 'TEXT',
    'torrent_created_at': 'INTEGER',
    'is_private': 'INTEGER',
    'piece_length': 'INTEGER',
    'piece_count': 'INTEGER',
    'metainfo_bytes': 'INTEGER',
    'metainfo_version': 'INTEGER NOT NULL DEFAULT 0',
    'qbittorrent_resume_path': 'TEXT',
    'qbittorrent_resume_digest': 'TEXT',
    'source_uris': 'TEXT',
    'sort_tracker': 'TEXT',
    'sort_tracker_count': 'INTEGER',
    'source_uri': 'TEXT',
    'modified_at': 'INTEGER',
    'search_name': 'TEXT',
    'search_group': 'TEXT',
    'sort_name': 'TEXT',
  };
  static const maxPageSize = 1000;
  static const sortOptions = {
    SortOption.nameAsc,
    SortOption.nameDesc,
    SortOption.dateAsc,
    SortOption.dateDesc,
    SortOption.dateCreatedAsc,
    SortOption.dateCreatedDesc,
    SortOption.sizeAsc,
    SortOption.sizeDesc,
    SortOption.typeAsc,
    SortOption.typeDesc,
  };
  final Database db;
  TorrentRepository(this.db);

  Future<void> initialize() async {
    if (await _hasCurrentSchema()) return;
    await db.execute('''CREATE TABLE IF NOT EXISTS torrents (
      hash TEXT PRIMARY KEY, name TEXT NOT NULL, torrent_path TEXT NOT NULL,
      category TEXT NOT NULL, group_name TEXT NOT NULL DEFAULT '',
      total_bytes INTEGER NOT NULL, file_count INTEGER NOT NULL,
      status TEXT NOT NULL DEFAULT 'library', download_dir TEXT, gid TEXT,
      completed_bytes INTEGER NOT NULL DEFAULT 0,
      download_speed INTEGER NOT NULL DEFAULT 0, error TEXT,
      added_at INTEGER NOT NULL, source_uri TEXT)''');
    final pendingMigrations = await db.runAppTransaction((txn) async {
      final columns = await txn.rawQuery('PRAGMA table_info(torrents)');
      final existing = columns.map((column) => column['name']).toSet();
      for (final definition in _additionalColumns.entries) {
        if (!existing.contains(definition.key)) {
          await txn.execute(
            'ALTER TABLE torrents ADD COLUMN ${definition.key} ${definition.value}',
          );
        }
      }
      // Schema changes are short. Persist unfinished work in the same commit
      // so a restart resumes it rather than treating new columns as migrated.
      await txn.execute('''CREATE TABLE IF NOT EXISTS torrent_index_migrations (
        name TEXT PRIMARY KEY, completed INTEGER NOT NULL,
        last_hash TEXT NOT NULL DEFAULT '')''');
      for (final migration in {
        'trackers': ['sort_tracker', 'sort_tracker_count'],
        'search': ['search_name', 'search_group', 'sort_name'],
      }.entries) {
        final addedColumns = migration.value.any(
          (column) => !existing.contains(column),
        );
        await txn.insert(
          'torrent_index_migrations',
          {'name': migration.key, 'completed': addedColumns ? 0 : 1},
          conflictAlgorithm: addedColumns
              ? ConflictAlgorithm.replace
              : ConflictAlgorithm.ignore,
        );
      }
      // Track changes to the unfiltered newest-first order independently
      // of download progress, including writes from other app windows.
      await txn.execute('''CREATE TABLE IF NOT EXISTS torrent_newest_revision (
        id INTEGER PRIMARY KEY CHECK (id = 1), revision INTEGER NOT NULL)''');
      await txn.execute(
        'INSERT OR IGNORE INTO torrent_newest_revision VALUES (1, 0)',
      );
      for (final (name, event, condition) in [
        ('insert', 'INSERT', ''),
        ('delete', 'DELETE', ''),
        (
          'update',
          'UPDATE OF hash, modified_at, added_at',
          'WHEN OLD.hash IS NOT NEW.hash OR '
              'COALESCE(OLD.modified_at, OLD.added_at) IS NOT '
              'COALESCE(NEW.modified_at, NEW.added_at)',
        ),
      ]) {
        await txn.execute('''CREATE TRIGGER IF NOT EXISTS torrent_newest_$name
          AFTER $event ON torrents $condition BEGIN
            UPDATE torrent_newest_revision SET revision = revision + 1 WHERE id = 1;
          END''');
      }
      return (await txn.query(
        'torrent_index_migrations',
        columns: ['name'],
        where: 'completed = 0',
      )).map((row) => row['name'] as String).toList();
    });
    for (final migration in pendingMigrations) {
      if (migration == 'trackers' || migration == 'search') {
        await _backfillIndexKeys(migration);
      }
    }
    await db.execute(
      'CREATE INDEX IF NOT EXISTS torrent_status ON torrents(status, hash)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS torrent_category ON torrents(category, hash)',
    );
    for (final definition in [
      'torrent_name_sort ON torrents(COALESCE(sort_name, lower(name)), hash)',
      'torrent_size ON torrents(total_bytes, hash)',
      'torrent_added ON torrents(added_at, hash)',
      'torrent_modified ON torrents(COALESCE(modified_at, added_at), hash)',
      // Scan just the folded keys in display order for live substring search.
      // The existing ascending index reverses the hash tie-break on DESC.
      'torrent_search ON torrents(COALESCE(modified_at, added_at) DESC, '
          'hash, search_name, search_group)',
      'torrent_type_sort ON torrents(category, COALESCE(sort_name, lower(name)), hash)',
    ]) {
      await db.execute('CREATE INDEX IF NOT EXISTS $definition');
    }
    await db.execute('''CREATE TABLE IF NOT EXISTS torrent_sources (
      path TEXT PRIMARY KEY, hash TEXT NOT NULL REFERENCES torrents(hash) ON DELETE CASCADE,
      modified INTEGER NOT NULL, size INTEGER NOT NULL)''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS torrent_source_hash ON torrent_sources(hash)',
    );
  }

  Future<bool> _hasCurrentSchema() async {
    const objects = {
      'torrents',
      'torrent_sources',
      'torrent_status',
      'torrent_category',
      'torrent_name_sort',
      'torrent_size',
      'torrent_added',
      'torrent_modified',
      'torrent_search',
      'torrent_type_sort',
      'torrent_source_hash',
      'torrent_newest_revision',
      'torrent_newest_insert',
      'torrent_newest_delete',
      'torrent_newest_update',
    };
    final found = await db.rawQuery(
      'SELECT name FROM sqlite_master WHERE name IN '
      '(${List.filled(objects.length + 1, '?').join(',')})',
      [...objects, 'torrent_index_migrations'],
    );
    final names = found.map((row) => row['name']).toSet();
    if (!names.containsAll(objects)) return false;
    final columns = (await db.rawQuery(
      'PRAGMA table_info(torrents)',
    )).map((row) => row['name']).toSet();
    if (!columns.containsAll(_additionalColumns.keys)) return false;
    // Previous builds committed schema and backfills atomically. Their ready
    // libraries also need no write just to add our new migration bookkeeping.
    if (!names.contains('torrent_index_migrations')) return true;
    final rows = await db.query(
      'torrent_index_migrations',
      columns: ['name', 'completed'],
      where: 'name IN (?, ?)',
      whereArgs: ['trackers', 'search'],
    );
    final completed = {
      for (final row in rows)
        if (row['completed'] == 1) row['name'],
    };
    // Opening an up-to-date library is read-only: it must not request a write
    // lock while another app window/process is importing or updating progress.
    return completed.containsAll({'trackers', 'search'});
  }

  Future<void> _backfillIndexKeys(String migration) async {
    final trackers = migration == 'trackers';
    while (true) {
      // A batch inside one outer transaction still holds SQLite's lock for
      // the entire library. Commit each page so preferences/tags can proceed.
      final hasMore = await db.runAppTransaction((txn) async {
        final progress = (await txn.query(
          'torrent_index_migrations',
          where: 'name = ?',
          whereArgs: [migration],
        )).single;
        if (progress['completed'] == 1) return false;
        final rows = await txn.query(
          'torrents',
          columns: trackers
              ? ['hash', 'trackers']
              : ['hash', 'name', 'group_name'],
          where: 'hash > ?',
          whereArgs: [progress['last_hash']],
          orderBy: 'hash',
          limit: 256,
        );
        if (rows.isEmpty) {
          await txn.update(
            'torrent_index_migrations',
            {'completed': 1},
            where: 'name = ?',
            whereArgs: [migration],
          );
          return false;
        }
        final batch = txn.batch();
        for (final row in rows) {
          batch.update(
            'torrents',
            trackers
                ? _trackerSort(row['trackers'] as String?)
                : {
                    'search_name': TextUtils.searchKey(row['name'] as String),
                    'sort_name': (row['name'] as String).toLowerCase(),
                    'search_group': TextUtils.searchKey(
                      row['group_name'] as String,
                    ),
                  },
            where: 'hash = ?',
            whereArgs: [row['hash']],
          );
        }
        batch.update(
          'torrent_index_migrations',
          {'last_hash': rows.last['hash']},
          where: 'name = ?',
          whereArgs: [migration],
        );
        await batch.commit(noResult: true);
        return true;
      });
      if (!hasMore) return;
      await Future<void>.delayed(Duration.zero);
    }
  }

  Future<bool> sourceUnchanged(String path, int modified, int size) async {
    final rows = await db.query(
      'torrent_sources',
      columns: ['hash'],
      where: 'path = ? AND modified = ? AND size = ?',
      whereArgs: [path, modified, size],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  /// Refresh needs names only, with no filesystem checks or metainfo rows.
  Future<Set<String>> knownFileNames() async {
    final names = <String>{};
    Future<void> append(String table, String cursor, String pathColumn) async {
      var after = '';
      while (true) {
        final rows = await db.query(
          table,
          columns: {cursor, pathColumn}.toList(),
          where: '$cursor > ?',
          whereArgs: [after],
          orderBy: cursor,
          limit: 2048,
        );
        if (rows.isEmpty) return;
        for (final row in rows) {
          after = row[cursor] as String;
          final path = row[pathColumn] as String;
          if (path.isNotEmpty) names.add(p.basename(path).toLowerCase());
        }
      }
    }

    await append('torrent_sources', 'path', 'path');
    await append('torrents', 'hash', 'torrent_path');
    return names;
  }

  /// Compact fingerprints only; scan startup reads the index in bounded pages.
  Stream<Map<String, Object?>> scanSources() async* {
    var after = '';
    while (true) {
      final rows = await db.rawQuery(
        '''SELECT s.path, s.hash, s.modified, s.size, t.torrent_path, t.metainfo_version
        FROM torrent_sources s JOIN torrents t ON t.hash = s.hash
        WHERE s.path > ? ORDER BY s.path LIMIT 512''',
        [after],
      );
      if (rows.isEmpty) return;
      for (final row in rows) {
        after = row['path'] as String;
        yield row;
      }
    }
  }

  Stream<String> storedPaths() async* {
    await for (final file in storedFiles()) {
      yield file.path;
    }
  }

  Stream<({String hash, String path})> storedFiles() async* {
    var after = '';
    while (true) {
      final rows = await db.query(
        'torrents',
        columns: ['hash', 'torrent_path'],
        where: 'hash > ?',
        whereArgs: [after],
        orderBy: 'hash',
        limit: 512,
      );
      if (rows.isEmpty) return;
      for (final row in rows) {
        after = row['hash'] as String;
        final path = row['torrent_path'] as String;
        if (path.isNotEmpty) yield (hash: after, path: path);
      }
    }
  }

  Future<void> recordSource(
    String hash,
    String path,
    int modified,
    int size,
  ) async {
    await db.insert('torrent_sources', {
      'path': path,
      'hash': hash,
      'modified': modified,
      'size': size,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<TorrentEntry> importMagnet(MagnetLink link, {bool touch = false}) =>
      db.runAppTransaction((txn) async {
        final rows = await txn.query(
          'torrents',
          where: 'hash = ?',
          whereArgs: [link.hash],
          limit: 1,
        );
        final previous = rows.isEmpty
            ? null
            : TorrentEntry.fromMap(rows.single);
        final name = previous == null || previous.name == link.hash
            ? link.name
            : previous.name;
        final trackers = <String>{
          ...linkTrackers(link.uri),
          ...?previous?.trackers,
        };
        MagnetLink combined = link;
        if (previous?.sourceUri != null) {
          try {
            final original = MagnetLink.parse(previous!.sourceUri!);
            if (original.hash == link.hash) {
              combined = original.merge(link, displayName: name);
            }
          } on FormatException {
            // Keep non-magnet source URLs in source_uris below.
          }
        }
        combined = combined.withTrackers(trackers);
        trackers.addAll(linkTrackers(combined.uri));
        final now = DateTime.now().millisecondsSinceEpoch;
        await txn.rawInsert(
          '''INSERT OR IGNORE INTO torrents
      (hash, name, torrent_path, category, total_bytes, file_count, added_at, source_uri)
      VALUES (?, ?, '', 'other', 0, 0, ?, ?)''',
          [link.hash, name, now, combined.uri],
        );
        await txn.update(
          'torrents',
          {
            'source_uri': combined.uri,
            'source_uris': jsonEncode(
              {...?previous?.sourceUris, link.uri}.toList(),
            ),
            'trackers': jsonEncode(trackers.toList()),
            ..._trackerSort(jsonEncode(trackers.toList())),
            'name': name,
            'search_name': TextUtils.searchKey(name),
            'sort_name': name.toLowerCase(),
            'search_group': TextUtils.searchKey(previous?.group ?? ''),
            if (touch) 'modified_at': now,
          },
          where: 'hash = ?',
          whereArgs: [link.hash],
        );
        return TorrentEntry.fromMap(
          (await txn.query(
            'torrents',
            where: 'hash = ?',
            whereArgs: [link.hash],
            limit: 1,
          )).single,
        );
      });

  static List<String> linkTrackers(String uri) =>
      Uri.parse(uri).queryParametersAll['tr'] ?? const [];

  Future<void> recordSourceUri(String hash, String uri) =>
      db.runAppTransaction((txn) async {
        final rows = await txn.query(
          'torrents',
          where: 'hash = ?',
          whereArgs: [hash],
          limit: 1,
        );
        if (rows.isEmpty) return;
        final previous = TorrentEntry.fromMap(rows.single);
        await txn.update(
          'torrents',
          {
            'source_uris': jsonEncode({...previous.sourceUris, uri}.toList()),
            'source_uri':
                previous.sourceUri?.toLowerCase().startsWith('magnet:') == true
                ? previous.sourceUri
                : uri,
          },
          where: 'hash = ?',
          whereArgs: [hash],
        );
      });

  Future<void> importQbittorrentResume(
    QbittorrentResume resume,
    String archive,
    String digest, {
    required bool missingMetainfo,
  }) async {
    final previous = await get(resume.magnet.hash);
    await importMagnet(resume.magnet);
    final values = <String, Object?>{
      'qbittorrent_resume_path': archive,
      'qbittorrent_resume_digest': digest,
      if (previous?.downloadDir == null && resume.downloadDirectory != null)
        'download_dir': resume.downloadDirectory,
      if ((previous?.group.isEmpty ?? true) && resume.group != null) ...{
        'group_name': resume.group,
        'search_group': TextUtils.searchKey(resume.group!),
      },
      if (missingMetainfo) ...{
        'torrent_path': '',
        'name': resume.magnet.name,
        'search_name': TextUtils.searchKey(resume.magnet.name),
        'sort_name': resume.magnet.name.toLowerCase(),
        'trackers': jsonEncode(resume.trackers),
      },
    };
    // Never translate qBit's piece flags/cumulative traffic into verified aria2
    // progress, and never reset this app's existing download task or counters.
    await update(resume.magnet.hash, values);
  }

  Future<bool> import(
    TorrentMetainfo info,
    String archivePath,
    String source,
    int modified,
    int size,
  ) => db.runAppTransaction((txn) async {
    final previousRows = await txn.query(
      'torrents',
      where: 'hash = ?',
      whereArgs: [info.hash],
      limit: 1,
    );
    final previous = previousRows.isEmpty
        ? null
        : TorrentEntry.fromMap(previousRows.single);
    await txn.rawInsert(
      '''INSERT OR IGNORE INTO torrents
      (hash, name, torrent_path, category, total_bytes, file_count, added_at)
      VALUES (?, ?, ?, ?, ?, ?, ?)''',
      [
        info.hash,
        info.name,
        archivePath,
        info.category,
        info.totalBytes,
        info.fileCount,
        DateTime.now().millisecondsSinceEpoch,
      ],
    );
    // `changes()` is connection-local and read inside the same transaction.
    final changed =
        (await txn.rawQuery('SELECT changes() AS n')).first['n'] == 1;
    await txn.insert('torrent_sources', {
      'path': source,
      'hash': info.hash,
      'modified': modified,
      'size': size,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    // Re-import repairs a missing archive without resetting download state.
    await txn.update(
      'torrents',
      {
        'torrent_path': archivePath,
        'name': info.name,
        'category': info.category,
        'total_bytes': info.totalBytes,
        'file_count': info.fileCount,
        'trackers': jsonEncode(
          {...?previous?.trackers, ...info.trackers}.toList(),
        ),
        ..._trackerSort(
          jsonEncode({...?previous?.trackers, ...info.trackers}.toList()),
        ),
        'comment': info.comment,
        'created_by': info.createdBy,
        'torrent_created_at': info.creationDate,
        'is_private': info.isPrivate == null ? null : (info.isPrivate! ? 1 : 0),
        'piece_length': info.pieceLength,
        'piece_count': info.pieceCount,
        'metainfo_bytes': size,
        'metainfo_version': 1,
        'search_name': TextUtils.searchKey(info.name),
        'sort_name': info.name.toLowerCase(),
      },
      where: 'hash = ?',
      whereArgs: [info.hash],
    );
    // A duplicate in an older source/archive must not push a newer torrent
    // down the list just because that directory was scanned last.
    await txn.rawUpdate(
      'UPDATE torrents SET modified_at = MAX(COALESCE(modified_at, 0), ?) WHERE hash = ?',
      [modified ~/ 1000, info.hash],
    );
    return changed;
  });

  Future<int?> offsetInNewestOrder(String hash) async {
    final rows = await db.query(
      'torrents',
      columns: ['added_at', 'modified_at'],
      where: 'hash = ?',
      whereArgs: [hash],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final date = rows.single['modified_at'] ?? rows.single['added_at'];
    final count = await db.rawQuery(
      'SELECT COUNT(*) AS n FROM torrents WHERE '
      'COALESCE(modified_at, added_at) > ? OR '
      '(COALESCE(modified_at, added_at) = ? AND hash < ?)',
      [date, date, hash],
    );
    return count.single['n'] as int;
  }

  /// Seeks from a loaded row while its newest-first snapshot is still valid.
  /// Returns null if an import, removal or date change invalidated the cursor.
  Future<TorrentPage?> nextNewestPage({
    required TorrentEntry after,
    required int revision,
    required int total,
    required int limit,
  }) async {
    // Seek the two ranges separately to use the mixed DESC/ASC index. Each
    // range reads at most one batch, even when the dates are heavily tied.
    final rows = await db.rawQuery(
      '''WITH version AS (SELECT revision FROM torrent_newest_revision WHERE id = 1),
        tied AS (SELECT * FROM torrents INDEXED BY torrent_search
          WHERE (SELECT revision FROM version) = ?4
            AND COALESCE(modified_at, added_at) = ?1 AND hash > ?2
          ORDER BY hash LIMIT ?3),
        older AS (SELECT * FROM torrents INDEXED BY torrent_search
          WHERE (SELECT revision FROM version) = ?4
            AND COALESCE(modified_at, added_at) < ?1
          ORDER BY COALESCE(modified_at, added_at) DESC, hash LIMIT ?3),
        page AS (SELECT * FROM (SELECT * FROM tied UNION ALL SELECT * FROM older)
          ORDER BY COALESCE(modified_at, added_at) DESC, hash LIMIT ?3)
      SELECT page.*, version.revision AS _newest_revision FROM version LEFT JOIN page ON 1
      ORDER BY COALESCE(modified_at, added_at) DESC, hash''',
      [
        after.modifiedAt.millisecondsSinceEpoch,
        after.hash,
        limit.clamp(1, maxPageSize),
        revision,
      ],
    );
    if (rows.first['_newest_revision'] != revision) return null;
    return TorrentPage(
      [
        for (final row in rows)
          if (row['hash'] != null) TorrentEntry.fromMap(row),
      ],
      total,
      newestRevision: revision,
    );
  }

  /// Fetches one sorted range and its matching total in the same snapshot.
  /// [allowLargeResult] lets the browser refresh its full loaded range.
  /// [expectedPrefix] checks the comma-separated hashes before [offset]
  /// against that snapshot so the browser can safely append the range.
  Future<TorrentPage> page({
    int offset = 0,
    int limit = 80,
    bool allowLargeResult = false,
    String? expectedPrefix,
    String query = '',
    String? status,
    String? category,
    SortOption sort = SortOption.dateDesc,
    TorrentSort? detailSort,
    bool useRegex = false,
    bool Function()? isCancelled,
  }) async {
    final where = <String>[];
    final args = <Object?>[];
    final regex = useRegex && query.trim().isNotEmpty
        ? RegExp(query.trim(), caseSensitive: false)
        : null;
    if (isCancelled?.call() ?? false) return const TorrentPage([], 0);
    if (regex == null && query.trim().isNotEmpty) {
      // Check longer (typically more selective) terms first. A word cannot
      // cross the space separating name and group.
      final words = TextUtils.searchWords(query).toSet().toList()
        ..sort((a, b) => b.length.compareTo(a.length));
      for (final word in words) {
        final n = args.length + 1;
        final text =
            '(instr(COALESCE(search_name, lower(name)), ?$n) > 0 OR '
            'instr(COALESCE(search_group, lower(group_name)), ?$n) > 0)';
        // Short digit runs like "222" occur somewhere in ~1% of hex info
        // hashes, so a substring match on the hash floods results with
        // unrelated torrents. Only a hash prefix of 8+ hex digits counts.
        where.add(
          _isHashPrefix(word)
              ? '($text OR lower(substr(hash, 1, length(?$n))) = ?$n)'
              : text,
        );
        args.add(word);
      }
    }
    final searchIndex = where.isNotEmpty && status == null && category == null
        ? 'INDEXED BY torrent_search'
        : '';
    if (status != null) {
      where.add('status = ?${args.length + 1}');
      args.add(status);
    }
    if (category != null) {
      where.add('category = ?${args.length + 1}');
      args.add(category);
    }
    final clause = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}';
    // SQLite NOCASE only folds ASCII. Match the file browser's Dart lowercase
    // comparison for non-ASCII names too, while sorting before pagination.
    const nameOrder = 'COALESCE(sort_name, lower(name))';
    final order =
        detailSort?.orderBy ??
        switch (sort) {
          SortOption.nameDesc => '$nameOrder DESC',
          SortOption.sizeAsc => 'total_bytes ASC',
          SortOption.sizeDesc => 'total_bytes DESC',
          SortOption.dateAsc => 'COALESCE(modified_at, added_at) ASC',
          SortOption.dateDesc => 'COALESCE(modified_at, added_at) DESC',
          SortOption.dateCreatedAsc => 'added_at ASC',
          SortOption.dateCreatedDesc => 'added_at DESC',
          SortOption.typeAsc => 'category ASC, $nameOrder ASC',
          SortOption.typeDesc => 'category DESC, $nameOrder ASC',
          _ => '$nameOrder ASC',
        };
    final start = offset < 0 ? 0 : offset;
    final take = allowLargeResult ? max(1, limit) : limit.clamp(1, maxPageSize);
    if (regex != null) {
      final trimmed = query.trim().toLowerCase();
      final hashPrefix = _isHashPrefix(trimmed) ? trimmed : null;
      final includeHash = hashPrefix != null || expectedPrefix != null;
      return db.runAppTransaction((txn) async {
        if (isCancelled?.call() ?? false) return const TorrentPage([], 0);
        // Run the ordered scan once. In particular, a property sort must not
        // sort the entire library again for each buffer of candidate names.
        final ids = <int>[];
        final prefix = expectedPrefix == null ? null : StringBuffer();
        var count = 0;
        final cursor = await txn.rawQueryCursor(
          'SELECT rowid AS id, name, group_name${includeHash ? ', hash' : ''} '
          'FROM torrents $clause ORDER BY $order, hash',
          args,
          bufferSize: 512,
        );
        try {
          while (await cursor.moveNext()) {
            if (isCancelled?.call() ?? false) return const TorrentPage([], 0);
            final row = cursor.current;
            if (!regex.hasMatch(row['name'] as String) &&
                !regex.hasMatch(row['group_name'] as String) &&
                !(hashPrefix != null &&
                    (row['hash'] as String).toLowerCase().startsWith(
                      hashPrefix,
                    ))) {
              continue;
            }
            if (count < start) {
              if (prefix != null) {
                if (count > 0) prefix.write(',');
                prefix.write(row['hash']);
              }
            } else if (ids.length < take) {
              ids.add(row['id'] as int);
            }
            count++;
          }
        } finally {
          await cursor.close();
        }
        // Fetch wide rows only for this page, in the same snapshot. Stay
        // below the SQLite variable limit for large result sets.
        final entries = <int, TorrentEntry>{};
        for (var i = 0; i < ids.length; i += 500) {
          if (isCancelled?.call() ?? false) return const TorrentPage([], 0);
          final batch = ids.skip(i).take(500).toList();
          final rows = await txn.rawQuery(
            'SELECT rowid AS id, * FROM torrents WHERE rowid IN '
            '(${List.filled(batch.length, '?').join(',')})',
            batch,
          );
          for (final row in rows) {
            entries[row['id'] as int] = TorrentEntry.fromMap(row);
          }
        }
        final library = await txn.rawQuery(
          'SELECT COUNT(*) AS n FROM torrents',
        );
        return TorrentPage(
          [for (final id in ids) entries[id]!],
          count,
          libraryTotal: library.single['n'] as int,
          prefixMatches: prefix == null || prefix.toString() == expectedPrefix,
        );
      });
    }
    // One SELECT keeps count/page on the same snapshot without BEGIN IMMEDIATE.
    // Numbered parameters let both subqueries reuse the filters' bindings.
    final newest = detailSort == null && sort == SortOption.dateDesc;
    final unfilteredNewest = newest && where.isEmpty;
    final pageIndex = unfilteredNewest
        ? 'INDEXED BY torrent_search'
        : newest
        ? searchIndex
        : '';
    final revisionColumn = unfilteredNewest
        ? ', (SELECT revision FROM torrent_newest_revision WHERE id = 1) AS _newest_revision'
        : '';
    final libraryCount = where.isEmpty
        ? ''
        : ', (SELECT COUNT(*) FROM torrents) AS _library_total';
    // Compare the ordered hashes in SQLite so only the requested wide rows
    // cross to Dart even when the browser has loaded a large prefix.
    final prefixCheck = expectedPrefix == null
        ? ''
        : '''
        , COALESCE((SELECT group_concat(hash) FROM (
            SELECT hash FROM torrents $pageIndex $clause ORDER BY $order, hash
            LIMIT ?${args.length + 2}
          )), '') = ?${args.length + 3} AS _prefix_matches''';
    final rows = await db.rawQuery(
      '''WITH total AS (SELECT COUNT(*) AS n FROM torrents $searchIndex $clause),
      page AS (SELECT * FROM torrents $pageIndex $clause ORDER BY $order, hash
        LIMIT ?${args.length + 1} OFFSET ?${args.length + 2})
      SELECT page.*, total.n AS _page_total $libraryCount $prefixCheck $revisionColumn
      FROM total LEFT JOIN page ON 1
      ORDER BY $order, hash''',
      [...args, take, start, ?expectedPrefix],
    );
    return TorrentPage(
      rows
          .where((row) => row['hash'] != null)
          .map(TorrentEntry.fromMap)
          .toList(),
      rows.first['_page_total'] as int,
      libraryTotal: rows.first['_library_total'] as int?,
      prefixMatches: (rows.first['_prefix_matches'] as int? ?? 1) == 1,
      newestRevision: rows.first['_newest_revision'] as int?,
    );
  }

  static final _hashPrefixPattern = RegExp(r'^[0-9a-f]{8,}$');

  static bool _isHashPrefix(String word) => _hashPrefixPattern.hasMatch(word);

  Future<TorrentEntry?> get(String hash) async {
    final rows = await db.query(
      'torrents',
      where: 'hash = ?',
      whereArgs: [hash],
      limit: 1,
    );
    return rows.isEmpty ? null : TorrentEntry.fromMap(rows.first);
  }

  Future<void> update(String hash, Map<String, Object?> values) async {
    // The first import owns this timestamp, including imports from other clients.
    final changes = Map<String, Object?>.of(values)..remove('added_at');
    if (changes.isEmpty) return;
    await db.update(
      'torrents',
      {
        ...changes,
        if (values.containsKey('trackers'))
          ..._trackerSort(values['trackers'] as String?),
        if (values['name'] is String)
          'search_name': TextUtils.searchKey(values['name'] as String),
        if (values['name'] is String)
          'sort_name': (values['name'] as String).toLowerCase(),
        if (values['group_name'] is String)
          'search_group': TextUtils.searchKey(values['group_name'] as String),
      },
      where: 'hash = ?',
      whereArgs: [hash],
    );
  }

  static Map<String, Object?> _trackerSort(String? encoded) {
    final trackers = encoded == null ? const [] : jsonDecode(encoded) as List;
    return {
      'sort_tracker': trackers.isEmpty
          ? null
          : (trackers.first as String).toLowerCase(),
      'sort_tracker_count': trackers.length,
    };
  }

  /// Downloads aria2 is running or has queued. Paused ones are left out:
  /// nothing about them changes until the user resumes them.
  Future<List<TorrentEntry>> pending({
    String after = '',
    int limit = 64,
  }) async {
    final rows = await db.query(
      'torrents',
      where: "status IN ('active', 'waiting') AND hash > ?",
      whereArgs: [after],
      orderBy: 'hash',
      limit: limit,
    );
    return rows.map(TorrentEntry.fromMap).toList();
  }

  Future<List<String>> sources(String hash) async => (await db.query(
    'torrent_sources',
    columns: ['path'],
    where: 'hash = ?',
    whereArgs: [hash],
    limit: 200,
  )).map((r) => r['path'] as String).toList();

  Future<void> remove(String hash) => db.runAppTransaction((txn) async {
    await txn.delete('torrent_sources', where: 'hash = ?', whereArgs: [hash]);
    await txn.delete('torrents', where: 'hash = ?', whereArgs: [hash]);
  });
}
