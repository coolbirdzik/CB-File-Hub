import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;

import '../app_insights/app_insights_models.dart';
import '../disk_cleaner/app_storage/running_processes.dart';
import '../disk_cleaner/cleaner_installed_apps.dart';
import '../disk_cleaner/temp_folder_analysis.dart';
import '../disk_cleaner/temp_folder_probe.dart';

/// Installed apps and their last-launch evidence, for naming the app behind
/// a temp entry. Null [apps] means the inventory could not be read.
typedef TempAppEvidence = ({
  List<InstalledAppInfo>? apps,
  Map<String, AppUsageEvidence> usage,
});

/// CB Agent skill: analyse the temp folder entry by entry and say, from
/// evidence, what can be cleaned, what needs review and what is in use.
///
/// Read-only. Deletion goes through `delete_file` with exact paths, which
/// asks the user for approval.
class TempFolderSkill {
  static const String toolName = 'analyze_temp_folder';
  static const Set<String> names = {toolName};

  static const String skillBlock = '''

**Temp folder skill (%TEMP% / TMPDIR analysis):**

- **analyze_temp_folder** — {"folder":"optional subfolder of the temp folder, e.g. \\"claude\\"","group":"optional group id such as \\"g3\\"","verdict":"CLEAN|REVIEW|KEEP","min_size_mb":0,"limit":12,"offset":0,"refresh":false} → read-only. Measures every top-level entry of the temp folder (or of `folder` inside it): size, files, last activity (newest write/creation time), whether its newest files are open in another process right now, which app made it, whether that app is running (running_process names the match; a match by name only is a hint, say so when the owner is unknown), and the app's last launch (UserAssist/Prefetch estimate). owner "unknown" means no app could be identified, not that none exists. Returns groups of similar entries (flutter_tools.*, scoped_dir*, {GUID}, *.log …) with CLEAN/REVIEW/KEEP counts and sizes. Pass `group` or `verdict` to list exact entries (paths) page by page. Results are cached for 3 minutes; refresh:true measures again.

Workflow for "what in temp can I delete / which apps still use temp":
1. Call analyze_temp_folder {} first. Summarise totals and the largest groups: owner app, size, how long since anything changed, whether the app is running, verdict split.
2. Drill into big or unclear groups with {"group":"gN"}; drill into a big folder with {"folder":"<entry name>"} (for example a tool folder that holds one subfolder per session).
3. Explain each verdict with its evidence codes:
   - open_files: a running process holds files open → KEEP, it is in use now.
   - changed_today → KEEP; changed_this_week → REVIEW (may belong to work in progress or an installer that is still running).
   - owner_running: the app that made it is running now → REVIEW unless it is a per_run_folder.
   - per_run_folder: the tool makes a new folder for each run and only uses its newest one; old ones are leftovers.
   - unchanged_7d: unchanged for 7+ days and nothing open → CLEAN. It says nothing about the app by itself: read app_running.
   - owner_unknown: no app could be identified, so whether it is running is unknown. Say "app unknown", never "app not running".
   - processes_unknown / no_time / partial → REVIEW: evidence is missing.
   Before answering, call web_search once with the largest owners or folder names you cannot explain (up to 5), and name the site you relied on. The evidence codes decide the verdict; the web only explains what the folder is for.
4. Be honest about limits: no evidence proves a file is unused. Never call an entry "unused" or "no longer used". Say what was observed: "not changed for 23 days, nothing open, Flutter is running but only uses its newest folder". app_last_opened is an estimate and unknown means unknown. installed:false is never claimed; a missing installed flag only means the app was not matched.
5. Deleting: only when the user asks.
   - A few large CLEAN folders or files: list them with {"verdict":"CLEAN","min_size_mb":100}, then call delete_file with those exact paths; the user approves the list. delete_file moves them to the Recycle Bin, so the space returns only after it is emptied: say so.
   - The many small entries (thousands of *.log, *.tmp, {GUID} files): do not delete them one page at a time. Point the user to Smart Clean in the Cleaner, which skips files changed in the last 7 days and files in use, the same rules as this analysis.
   - Never pass the temp folder itself, KEEP entries, or REVIEW entries the user did not name. Do not use clean_disk_junk for this: it ignores these verdicts.
6. Answer in the app language with a short table: group/path, owner app, size, last change, app running?, verdict, reason.
''';

  /// The temp folders this skill may read: the user temp folder and, on
  /// Windows, the system one.
  static List<String> roots() {
    final roots = <String>[Directory.systemTemp.path];
    if (Platform.isWindows) {
      final systemRoot = Platform.environment['SystemRoot'] ?? r'C:\Windows';
      roots.add(p.windows.join(systemRoot, 'Temp'));
    }
    return roots;
  }

  final Future<TempAppEvidence> Function()? loadAppEvidence;

  /// Injected in tests; null reads `tasklist` and classifies inside an
  /// isolate, so the UI thread never waits for either.
  final RunningProcesses Function()? processSnapshot;
  final DateTime Function() now;
  final Future<({List<TempEntryMeasure> entries, bool complete})> Function(
    String folder,
  )
  measure;
  final List<String> Function() tempRoots;

  TempFolderSkill({
    this.loadAppEvidence,
    this.processSnapshot,
    DateTime Function()? now,
    Future<({List<TempEntryMeasure> entries, bool complete})> Function(
      String folder,
    )?
    measure,
    List<String> Function()? tempRoots,
  }) : now = now ?? DateTime.now,
       measure =
           measure ??
           ((folder) => Isolate.run(() => TempFolderProbe.measure(folder))),
       tempRoots = tempRoots ?? roots;

  static const Duration cacheTtl = Duration(minutes: 3);
  final Map<String, TempFolderAnalysis> _cache = {};

  /// [maxChars] bounds the encoded result, like the other agent tools' page
  /// size, so a small local model's context is not flooded.
  Future<Map<String, Object?>> execute(
    Map<String, dynamic> args, {
    int maxChars = 7500,
  }) async {
    final error = validate(args);
    if (error != null) return {'ok': false, 'error': error};

    final rootList = tempRoots();
    final folder = _resolveFolder(args['folder'] as String?, rootList);
    if (folder == null) {
      return {
        'ok': false,
        'error':
            'folder must be inside a temp folder: ${rootList.join(' or ')}. '
            'Pass a name relative to the user temp folder, such as "claude".',
      };
    }
    if (!Directory(folder).existsSync()) {
      return {'ok': false, 'error': 'Folder not found: $folder'};
    }

    final key = folder.toLowerCase();
    var analysis = _cache[key];
    final current = now();
    if (args['refresh'] == true ||
        analysis == null ||
        current.difference(analysis.analyzedAt) > cacheTtl) {
      analysis = await _analyze(folder, rootList);
      _cache[key] = analysis;
    }
    return format(analysis, args, rootList, maxChars: maxChars);
  }

  static String? validate(Map<String, dynamic> args) {
    const allowed = {
      'folder',
      'group',
      'verdict',
      'min_size_mb',
      'limit',
      'offset',
      'refresh',
    };
    for (final key in args.keys) {
      if (!allowed.contains(key)) {
        return 'Unknown argument "$key". Expected ${allowed.join(', ')}.';
      }
    }
    for (final key in ['folder', 'group', 'verdict']) {
      final value = args[key];
      if (value != null && value is! String) return '$key must be a string.';
    }
    for (final key in ['min_size_mb', 'limit', 'offset']) {
      final value = args[key];
      if (value != null && (value is! int || value < 0)) {
        return '$key must be a non-negative integer.';
      }
    }
    final refresh = args['refresh'];
    if (refresh != null && refresh is! bool) return 'refresh must be a bool.';
    final verdict = args['verdict'] as String?;
    if (verdict != null && verdict.isNotEmpty && _verdictOf(verdict) == null) {
      return 'verdict must be CLEAN, REVIEW or KEEP.';
    }
    return null;
  }

  static TempVerdict? _verdictOf(String value) =>
      switch (value.trim().toUpperCase()) {
        'CLEAN' => TempVerdict.clean,
        'REVIEW' => TempVerdict.review,
        'KEEP' => TempVerdict.keep,
        _ => null,
      };

  /// The folder to analyse: a temp root, or a folder inside one given
  /// absolute or relative to the first root.
  static String? _resolveFolder(String? requested, List<String> roots) {
    final value = requested?.trim() ?? '';
    if (value.isEmpty) return p.normalize(roots.first);
    final absolute = p.isAbsolute(value)
        ? p.normalize(value)
        : p.normalize(p.join(roots.first, value));
    final lower = absolute.toLowerCase();
    for (final root in roots) {
      final rootLower = p.normalize(root).toLowerCase();
      if (lower == rootLower || p.isWithin(rootLower, lower)) return absolute;
    }
    return null;
  }

  Future<TempFolderAnalysis> _analyze(String folder, List<String> roots) async {
    final warnings = <String>[];
    final evidenceFuture = loadAppEvidence?.call().timeout(
      const Duration(seconds: 12),
      onTimeout: () {
        warnings.add('Installed-app inventory timed out; owners are guesses.');
        return (apps: null, usage: const <String, AppUsageEvidence>{});
      },
    );
    final measured = await measure(folder);
    if (measured.entries.isEmpty && !measured.complete) {
      warnings.add(
        'Could not list $folder (access denied?). Nothing was measured; '
        'this does not mean the folder is empty.',
      );
    }
    TempAppEvidence? evidence;
    try {
      evidence = await evidenceFuture;
    } on Object catch (error) {
      warnings.add('Installed-app inventory failed: $error');
    }
    final apps = evidence?.apps;
    final appList = apps == null || apps.isEmpty ? null : apps;
    final usage = evidence?.usage ?? const <String, AppUsageEvidence>{};
    final isRoot = roots.any(
      (root) => p.normalize(root).toLowerCase() == folder.toLowerCase(),
    );
    final contextName = isRoot ? null : p.basename(folder);
    final input = (
      folder: folder,
      at: now(),
      entries: measured.entries,
      complete: measured.complete,
      apps: appList,
      usage: usage,
      contextName: contextName,
      warnings: List<String>.of(warnings),
    );
    final snapshot = processSnapshot;
    if (snapshot != null) return _classify(input, snapshot());
    // tasklist and ~10k attributions would stall the UI for seconds.
    return Isolate.run(() => _classify(input, RunningProcesses.snapshot()));
  }

  /// Static, so the isolate closure carries only [input].
  static TempFolderAnalysis _classify(
    ({
      String folder,
      DateTime at,
      List<TempEntryMeasure> entries,
      bool complete,
      List<InstalledAppInfo>? apps,
      Map<String, AppUsageEvidence> usage,
      String? contextName,
      List<String> warnings,
    })
    input,
    RunningProcesses processes,
  ) {
    final apps = input.apps;
    return TempFolderClassifier(
      now: input.at,
      processes: processes,
      apps: apps == null ? null : CleanerInstalledApps(apps),
      usage: input.usage,
      contextName: input.contextName,
    ).analyze(
      input.folder,
      input.entries,
      complete: input.complete,
      inventoryLoaded: apps != null,
      warnings: input.warnings,
    );
  }

  // ---------------------------------------------------------------------------
  // Output
  // ---------------------------------------------------------------------------

  static const _reasonCodes = {
    TempReason.openFiles: 'open_files',
    TempReason.changedToday: 'changed_today',
    TempReason.changedThisWeek: 'changed_this_week',
    TempReason.noTime: 'no_time',
    TempReason.partial: 'partial',
    TempReason.ownerRunning: 'owner_running',
    TempReason.processesUnknown: 'processes_unknown',
    TempReason.perRunFolder: 'per_run_folder',
    TempReason.unchangedOneWeek: 'unchanged_7d',
    TempReason.ownerUnknown: 'owner_unknown',
  };

  /// The rows of [rows] that fit in [budget] characters of JSON, at least
  /// one, so every call makes progress.
  static List<Map<String, Object?>> _fit(
    Iterable<Map<String, Object?>> rows,
    int budget,
  ) {
    final fitted = <Map<String, Object?>>[];
    var used = 0;
    for (final row in rows) {
      final length = jsonEncode(row).length + 1;
      if (fitted.isNotEmpty && used + length > budget) break;
      fitted.add(row);
      used += length;
    }
    return fitted;
  }

  static String _verdictName(TempVerdict verdict) => switch (verdict) {
    TempVerdict.clean => 'CLEAN',
    TempVerdict.review => 'REVIEW',
    TempVerdict.keep => 'KEEP',
  };

  Map<String, Object?> format(
    TempFolderAnalysis analysis,
    Map<String, dynamic> args,
    List<String> roots, {
    int maxChars = 7500,
  }) {
    final current = analysis.analyzedAt;
    final minBytes = ((args['min_size_mb'] as int?) ?? 0) * 1024 * 1024;
    final verdictArg = (args['verdict'] as String?)?.trim() ?? '';
    final verdict = verdictArg.isEmpty ? null : _verdictOf(verdictArg);
    final groupId = (args['group'] as String?)?.trim() ?? '';
    final offset = (args['offset'] as int?) ?? 0;

    final all = analysis.entries.toList(growable: false);
    Map<String, Object?> totals(Iterable<TempEntryAssessment> entries) => {
      for (final v in TempVerdict.values)
        _verdictName(v): () {
          final picked = entries.where((e) => e.verdict == v);
          final bytes = picked.fold<int>(0, (s, e) => s + e.entry.bytes);
          return {'count': picked.length, 'size': _size(bytes)};
        }(),
    };

    final header = <String, Object?>{
      'ok': true,
      'folder': analysis.folder,
      if (analysis.folder.toLowerCase() !=
          p.normalize(roots.first).toLowerCase())
        'temp_root': roots.first,
      'analyzed_at': current.toIso8601String(),
      'entries': all.length,
      'total_size': _size(all.fold<int>(0, (s, e) => s + e.entry.bytes)),
      'verdicts': totals(all),
      'evidence': {
        'process_list': analysis.processesKnown ? 'read' : 'unavailable',
        'open_file_probe': analysis.lockProbeRan
            ? 'newest ${TempFolderProbe.probeFilesPerEntry} files per entry'
            : 'not available on this platform',
        'installed_apps': analysis.inventoryLoaded ? 'read' : 'unavailable',
        'measurement': analysis.complete ? 'complete' : 'partial',
      },
      if (analysis.warnings.isNotEmpty) 'warnings': analysis.warnings,
    };
    // Room left for rows after the header and the paging fields.
    final budget = maxChars - jsonEncode(header).length - 400;

    if (groupId.isEmpty && verdict == null) {
      final limit = ((args['limit'] as int?) ?? 12).clamp(1, 40);
      final groups = _fit(
        analysis.groups
            .where((g) => g.bytes >= minBytes)
            .skip(offset)
            .take(limit)
            .map((group) => _group(group, current)),
        budget,
      );
      final shown = offset + groups.length;
      final matching = analysis.groups.where((g) => g.bytes >= minBytes);
      return {
        ...header,
        'groups': groups,
        if (shown < matching.length) 'next_offset': shown,
        'groups_total': matching.length,
        'hint':
            'Pass {"group":"<id>"} or {"verdict":"CLEAN"} for exact paths; '
            '{"folder":"<entry name>"} to look inside one folder.',
      };
    }

    Iterable<TempEntryAssessment> picked = all;
    if (groupId.isNotEmpty) {
      final group = analysis.groups.where((g) => g.id == groupId).firstOrNull;
      if (group == null) {
        return {
          ...header,
          'ok': false,
          'error': 'Unknown group "$groupId". Call without group first.',
        };
      }
      picked = group.entries;
    }
    if (verdict != null) picked = picked.where((e) => e.verdict == verdict);
    final filtered = picked.where((e) => e.entry.bytes >= minBytes).toList()
      ..sort((a, b) => b.entry.bytes.compareTo(a.entry.bytes));
    final limit = ((args['limit'] as int?) ?? 25).clamp(1, 60);
    final page = _fit(
      filtered.skip(offset).take(limit).map((e) => _item(e, current)),
      budget,
    );
    final shown = offset + page.length;
    return {
      ...header,
      if (groupId.isNotEmpty) 'group': groupId,
      if (verdict != null) 'filter': _verdictName(verdict),
      'matching': {
        'count': filtered.length,
        'size': _size(filtered.fold<int>(0, (s, e) => s + e.entry.bytes)),
      },
      'items': page,
      if (shown < filtered.length) 'next_offset': shown,
    };
  }

  Map<String, Object?> _group(TempEntryGroup group, DateTime current) {
    final ages = [
      for (final e in group.entries)
        if (e.ageDays(current) != null) e.ageDays(current)!,
    ];
    final first = group.entries.first;
    final running = group.entries
        .map((e) => e.ownerRunning)
        .fold<bool?>(null, (a, b) => a == true || b == true ? true : a ?? b);
    final process = group.entries
        .map((e) => e.runningProcess)
        .whereType<String>()
        .firstOrNull;
    final lastOpened = group.entries
        .map((e) => e.ownerLastOpened)
        .whereType<DateTime>()
        .fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);
    final reasons = <String>{
      for (final e in group.entries)
        for (final r in e.reasons) _reasonCodes[r]!,
    };
    return {
      'id': group.id,
      'family': group.family,
      'owner': group.owner ?? 'unknown',
      if (group.entries.any((e) => e.installed)) 'installed': true,
      'app_running': running ?? 'unknown',
      'running_process': ?process,
      if (lastOpened != null) 'app_last_opened': _date(lastOpened),
      'entries': group.entries.length,
      'size': _size(group.bytes),
      if (ages.isNotEmpty) 'newest_change_days': ages.reduce(_min),
      if (ages.isNotEmpty) 'oldest_change_days': ages.reduce(_max),
      'verdicts': {
        for (final v in TempVerdict.values)
          if (group.countOf(v) > 0)
            _verdictName(v): '${group.countOf(v)} (${_size(group.bytesOf(v))})',
      },
      'reasons': reasons.toList(),
      'example': group.entries.length == 1
          ? first.entry.path
          : '${first.entry.path} (largest)',
    };
  }

  Map<String, Object?> _item(TempEntryAssessment e, DateTime current) => {
    'path': e.entry.path,
    'type': e.entry.isDirectory ? 'folder' : 'file',
    'size': _size(e.entry.bytes),
    if (e.entry.isDirectory) 'files': e.entry.files,
    'last_change': e.entry.lastActivity == null
        ? 'unknown'
        : '${_date(e.entry.lastActivity!)} (${e.ageDays(current)}d)',
    'owner': e.owner ?? 'unknown',
    'app_running': e.ownerRunning ?? 'unknown',
    if (e.runningProcess != null) 'running_process': e.runningProcess,
    if (e.ownerLastOpened != null) 'app_last_opened': _date(e.ownerLastOpened!),
    if (e.entry.probedFiles > 0)
      'open_files': '${e.entry.lockedFiles}/${e.entry.probedFiles} probed',
    'verdict': _verdictName(e.verdict),
    'why': [for (final r in e.reasons) _reasonCodes[r]],
  };

  static int _min(int a, int b) => a < b ? a : b;
  static int _max(int a, int b) => a > b ? a : b;

  static String _date(DateTime time) {
    final local = time.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)}';
  }

  static String _size(int bytes) {
    const units = ['B', 'KB', 'MB', 'GB', 'TB'];
    var value = bytes.toDouble();
    var unit = 0;
    while (value >= 1024 && unit < units.length - 1) {
      value /= 1024;
      unit++;
    }
    return unit == 0
        ? '$bytes B'
        : '${value.toStringAsFixed(value >= 100 ? 0 : 1)} ${units[unit]}';
  }
}
