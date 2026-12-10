import '../app_insights/app_insights_models.dart';
import 'app_storage/running_processes.dart';
import 'cleaner_installed_apps.dart';
import 'cleaner_item_origin.dart';
import 'cleaner_models.dart';
import 'cleaner_quick_clean.dart';

/// One top-level entry of a temp folder, as measured on disk.
class TempEntryMeasure {
  final String path;
  final String name;
  final bool isDirectory;
  final int bytes;
  final int files;

  /// Latest write or creation time of the entry or anything inside it.
  final DateTime? lastActivity;

  /// The path of the file that set [lastActivity], for attribution.
  final String? newestPath;

  /// False when the walk stopped early (entry or time budget, access denied).
  final bool complete;

  /// Files that another process holds open, out of [probedFiles] probed
  /// (the newest ones). Zero probed means no probe ran.
  final int lockedFiles;
  final int probedFiles;

  const TempEntryMeasure({
    required this.path,
    required this.name,
    required this.isDirectory,
    required this.bytes,
    required this.files,
    required this.lastActivity,
    this.newestPath,
    this.complete = true,
    this.lockedFiles = 0,
    this.probedFiles = 0,
  });
}

enum TempVerdict { clean, review, keep }

/// Why an entry got its verdict. Evidence only: none of these says the files
/// are unused, because a scan cannot know that.
enum TempReason {
  /// Another process holds files open right now.
  openFiles,

  /// Written or created in the last 24 hours.
  changedToday,

  /// Written or created in the last 7 days.
  changedThisWeek,

  /// No time could be read.
  noTime,

  /// The walk stopped early, so a newer file may have been missed.
  partial,

  /// The app that made it is running now.
  ownerRunning,

  /// The running-process list could not be read.
  processesUnknown,

  /// Folder created per run of its tool (flutter_tools.*, scoped_dir*):
  /// a running copy only uses its newest folder.
  perRunFolder,

  /// Unchanged for at least [CleanerQuickClean.tempMinAge] and nothing open.
  /// Says nothing about the app by itself: see [ownerRunning] and
  /// [ownerUnknown].
  unchangedOneWeek,

  /// No app could be identified, so whether it runs is unknown.
  ownerUnknown,
}

/// Verdict and evidence for one entry.
class TempEntryAssessment {
  final TempEntryMeasure entry;
  final String family;

  /// Display name of the app that made it; null when unknown.
  final String? owner;

  /// Matched to an installed app. False is never claimed: the inventory
  /// misses portable and command-line tools.
  final bool installed;

  /// True or false only when the process list was read and an owner is
  /// known; null otherwise.
  final bool? ownerRunning;

  /// The process (or installed app) behind [ownerRunning] being true.
  final String? runningProcess;

  /// The owner app's last launch from UserAssist/Prefetch: an estimate.
  final DateTime? ownerLastOpened;
  final AppUsageSource? ownerUsageSource;

  final TempVerdict verdict;
  final List<TempReason> reasons;

  const TempEntryAssessment({
    required this.entry,
    required this.family,
    required this.owner,
    required this.installed,
    required this.ownerRunning,
    this.runningProcess,
    required this.ownerLastOpened,
    required this.ownerUsageSource,
    required this.verdict,
    required this.reasons,
  });

  int? ageDays(DateTime now) {
    final last = entry.lastActivity;
    return last == null ? null : now.difference(last).inDays;
  }
}

/// Entries that share a name pattern and an owner.
class TempEntryGroup {
  final String id;
  final String family;
  final String? owner;
  final List<TempEntryAssessment> entries;

  TempEntryGroup(this.id, this.family, this.owner, this.entries);

  int get bytes => entries.fold(0, (sum, e) => sum + e.entry.bytes);

  int bytesOf(TempVerdict verdict) => entries
      .where((e) => e.verdict == verdict)
      .fold(0, (sum, e) => sum + e.entry.bytes);

  int countOf(TempVerdict verdict) =>
      entries.where((e) => e.verdict == verdict).length;
}

class TempFolderAnalysis {
  final String folder;
  final DateTime analyzedAt;
  final List<TempEntryGroup> groups;
  final bool processesKnown;
  final bool lockProbeRan;
  final bool inventoryLoaded;
  final bool complete;
  final List<String> warnings;

  const TempFolderAnalysis({
    required this.folder,
    required this.analyzedAt,
    required this.groups,
    required this.processesKnown,
    required this.lockProbeRan,
    required this.inventoryLoaded,
    required this.complete,
    this.warnings = const [],
  });

  Iterable<TempEntryAssessment> get entries =>
      groups.expand((group) => group.entries);
}

/// Classifies measured temp entries: who made each one, whether that app is
/// running, and a CLEAN/REVIEW/KEEP verdict from evidence alone.
///
/// CLEAN uses the same 7-day floor as Smart Clean
/// ([CleanerQuickClean.tempMinAge]), so both agree on what is old enough.
class TempFolderClassifier {
  final DateTime now;
  final RunningProcesses processes;
  final CleanerInstalledApps? apps;

  /// [InstalledAppInfo.id] → last-launch evidence.
  final Map<String, AppUsageEvidence> usage;

  /// Name of the folder being analysed when it is below the temp root (for
  /// example `claude`): the app behind it is usually the app behind its
  /// children, so its name also counts when matching processes.
  final String? contextName;

  TempFolderClassifier({
    required this.now,
    required this.processes,
    this.apps,
    this.usage = const {},
    this.contextName,
  });

  /// Lower-case process images, and their letters only, read once.
  late final Set<String> _images = {
    for (final exe in processes.executables) _basename(exe).toLowerCase(),
  };
  late final List<(String, String)> _stems = [
    for (final image in _images) (image, _letters(_stripExe(image))),
  ];
  late final Set<String> _contextTokens = _tokens(contextName).toSet();

  static const Duration keepWindow = Duration(days: 1);
  static Duration get reviewWindow => CleanerQuickClean.tempMinAge;

  /// An app that runs now keeps REVIEW on its non-per-run folders this long.
  static const Duration runningOwnerWindow = Duration(days: 30);

  TempFolderAnalysis analyze(
    String folder,
    List<TempEntryMeasure> measured, {
    bool complete = true,
    bool inventoryLoaded = false,
    List<String> warnings = const [],
  }) {
    final byKey = <String, List<TempEntryAssessment>>{};
    for (final entry in measured) {
      final assessed = assess(entry);
      byKey
          .putIfAbsent('${assessed.family}|${assessed.owner ?? ''}', () => [])
          .add(assessed);
    }
    final lists = byKey.values.toList()
      ..sort(
        (a, b) => _sum(b).compareTo(_sum(a)),
      );
    final groups = <TempEntryGroup>[
      for (final (index, list) in lists.indexed)
        TempEntryGroup(
          'g${index + 1}',
          list.first.family,
          list.first.owner,
          list..sort((a, b) => b.entry.bytes.compareTo(a.entry.bytes)),
        ),
    ];
    return TempFolderAnalysis(
      folder: folder,
      analyzedAt: now,
      groups: groups,
      processesKnown: !processes.unknown,
      lockProbeRan: measured.any((e) => e.probedFiles > 0),
      inventoryLoaded: inventoryLoaded,
      complete: complete && measured.every((e) => e.complete),
      warnings: warnings,
    );
  }

  static int _sum(List<TempEntryAssessment> list) =>
      list.fold(0, (sum, e) => sum + e.entry.bytes);

  TempEntryAssessment assess(TempEntryMeasure entry) {
    final family = familyOf(entry.name, isDirectory: entry.isDirectory);
    final origin = CleanerItemOrigins.of(
      JunkItem(
        path: _attributionPath(entry),
        sizeBytes: entry.bytes,
        categoryId: 'windows_temp',
      ),
      apps: apps,
    );
    final installed = origin.installedApp;
    // A folder's own name is not an app: it stays unknown unless matched.
    final owner =
        (origin.appIsFolder && installed == null ? null : origin.app) ??
        _familyOwner(family);
    final (running, runningProcess) = _ownerRunning(entry, origin, owner);
    final evidence = installed == null ? null : usage[installed.id];
    final perRun = _isPerRun(entry.name);

    final reasons = <TempReason>[];
    TempVerdict verdict;
    final last = entry.lastActivity;
    final age = last == null ? null : now.difference(last);
    if (entry.lockedFiles > 0) {
      verdict = TempVerdict.keep;
      reasons.add(TempReason.openFiles);
    } else if (age == null) {
      verdict = TempVerdict.review;
      reasons.add(TempReason.noTime);
    } else if (age < keepWindow) {
      verdict = TempVerdict.keep;
      reasons.add(TempReason.changedToday);
    } else if (age < reviewWindow) {
      verdict = TempVerdict.review;
      reasons.add(TempReason.changedThisWeek);
    } else if (!entry.complete) {
      verdict = TempVerdict.review;
      reasons.add(TempReason.partial);
    } else if (perRun) {
      verdict = TempVerdict.clean;
      reasons.add(TempReason.perRunFolder);
      reasons.add(TempReason.unchangedOneWeek);
    } else if (running == true && age < runningOwnerWindow) {
      verdict = TempVerdict.review;
      reasons.add(TempReason.ownerRunning);
    } else if (processes.unknown && age < runningOwnerWindow) {
      verdict = TempVerdict.review;
      reasons.add(TempReason.processesUnknown);
    } else {
      verdict = TempVerdict.clean;
      reasons.add(TempReason.unchangedOneWeek);
    }
    if (running == true && !reasons.contains(TempReason.ownerRunning)) {
      reasons.add(TempReason.ownerRunning);
    }
    if (!entry.complete && !reasons.contains(TempReason.partial)) {
      reasons.add(TempReason.partial);
    }
    if (owner == null && running != true) reasons.add(TempReason.ownerUnknown);

    return TempEntryAssessment(
      entry: entry,
      family: family,
      owner: owner,
      installed: installed != null,
      ownerRunning: running,
      runningProcess: runningProcess,
      ownerLastOpened: evidence?.lastOpenedAt,
      ownerUsageSource: evidence?.source,
      verdict: verdict,
      reasons: reasons,
    );
  }

  /// A file path that names the entry's own folder or file, so
  /// [CleanerItemOrigins] can see the app behind it.
  static String _attributionPath(TempEntryMeasure entry) {
    if (!entry.isDirectory) return entry.path;
    final newest = entry.newestPath;
    if (newest != null && newest.length > entry.path.length) return newest;
    final sep = entry.path.contains('\\') ? '\\' : '/';
    return '${entry.path}${sep}x';
  }

  // ---------------------------------------------------------------------------
  // Running apps
  // ---------------------------------------------------------------------------

  /// Process images that belong to apps named by [CleanerItemOrigins] or by
  /// a family, when the app is not an installed entry with executables.
  static const Map<String, List<String>> _processesByOwner = {
    'flutter': [
      'dart.exe',
      'dartvm.exe',
      'dartaotruntime.exe',
      'flutter_tester.exe',
    ],
    'microsoft visual studio code': ['code.exe'],
    'microsoft edge': ['msedge.exe', 'msedgewebview2.exe'],
    'google chrome': ['chrome.exe'],
    'chromium-based app': [
      'chrome.exe',
      'msedge.exe',
      'msedgewebview2.exe',
      'code.exe',
      'brave.exe',
      'opera.exe',
      'vivaldi.exe',
    ],
    'npm': ['node.exe'],
    'pip': ['python.exe', 'pythonw.exe'],
    'gradle': ['java.exe'],
    '.net': ['dotnet.exe'],
    'nvidia': ['nvcontainer.exe', 'nvidia overlay.exe'],
    'onedrive': ['onedrive.exe'],
    'steam': ['steam.exe', 'steamwebhelper.exe'],
    'discord': ['discord.exe'],
    'microsoft teams': ['ms-teams.exe', 'teams.exe'],
    'zoom': ['zoom.exe'],
    'outlook': ['outlook.exe'],
    'winget': ['winget.exe'],
    'chocolatey': ['choco.exe'],
  };

  static const Set<String> _genericTokens = {
    'temp',
    'tmp',
    'cache',
    'caches',
    'setup',
    'update',
    'updates',
    'updater',
    'install',
    'installer',
    'logs',
    'data',
    'files',
    'windows',
    'microsoft',
    'system',
    'stable',
    'user',
    'local',
    'diagnostics',
    'window',
    'startup',
    'portable',
    'service',
    'server',
    'helper',
    'host',
    'runtime',
    'engine',
    'archive',
    'review',
    'shared',
    'tool',
    'tools',
    'manager',
    'extracted',
    'debug',
    'release',
  };

  /// True when a running process plausibly belongs to the entry's app; false
  /// when an owner is known and nothing matches; null when the process list
  /// is unknown, or no owner is known and no process name resembles the
  /// entry. Errs towards true: a wrong "running" only costs a REVIEW, a
  /// wrong "not running" could mean a wrong CLEAN.
  ///
  /// The process image that matched comes back with true, so a match by
  /// name alone can be shown and judged.
  (bool?, String?) _ownerRunning(
    TempEntryMeasure entry,
    CleanerItemOrigin origin,
    String? owner,
  ) {
    if (processes.unknown) return (null, null);
    final installed = origin.installedApp;
    if (installed != null && processes.runs(installed)) {
      return (true, CleanerInstalledApps.displayName(installed));
    }
    final known = _processesByOwner[owner?.toLowerCase()];
    final knownMatch = known?.where(_images.contains).firstOrNull;
    if (knownMatch != null) return (true, knownMatch);
    final tokens = {
      ..._tokens(owner),
      if (entry.isDirectory) ..._tokens(entry.name),
      ..._contextTokens,
    };
    for (final (image, stem) in _stems) {
      if (stem.length < 4) continue;
      for (final token in tokens) {
        // Short words only match a whole process name: "file" must not
        // match "cbfilehub", nor "next" any process that contains it.
        if (stem == token ||
            (token.length >= 5 && stem.contains(token)) ||
            (stem.length >= 5 && token.contains(stem))) {
          return (true, image);
        }
      }
    }
    return (owner == null && installed == null ? null : false, null);
  }

  static final RegExp _nonLetters = RegExp('[^a-z]+');
  static final RegExp _separator = RegExp(r'[\\/]');

  static Iterable<String> _tokens(String? value) sync* {
    if (value == null) return;
    for (final word in value.toLowerCase().split(_nonLetters)) {
      if (word.length >= 4 && !_genericTokens.contains(word)) yield word;
    }
  }

  static String _letters(String value) =>
      value.toLowerCase().replaceAll(_nonLetters, '');

  static String _stripExe(String image) =>
      image.endsWith('.exe') ? image.substring(0, image.length - 4) : image;

  static String _basename(String path) =>
      path.substring(path.lastIndexOf(_separator) + 1);

  // ---------------------------------------------------------------------------
  // Families
  // ---------------------------------------------------------------------------

  /// Tools that make a new folder per run and only use the newest one.
  static final List<RegExp> _perRun = [
    RegExp(r'^flutter_tools\.', caseSensitive: false),
    RegExp(r'^scoped_dir', caseSensitive: false),
    RegExp(r'^_mei\d+$', caseSensitive: false),
    RegExp(r'^is-[0-9a-z]+\.tmp$', caseSensitive: false),
    RegExp(r'^msi[0-9a-f]+\.tmp$', caseSensitive: false),
    RegExp(r'^(pip|npm)-', caseSensitive: false),
    RegExp(r'^chrome_', caseSensitive: false),
    RegExp(r'^dart_', caseSensitive: false),
    RegExp(r'^cb_(archive|codex_cli)_', caseSensitive: false),
    RegExp(r'^cb-ftps?(-upload)?-', caseSensitive: false),
  ];

  static bool _isPerRun(String name) => _perRun.any((r) => r.hasMatch(name));

  static final List<(RegExp, String)> _families = [
    (RegExp(r'^flutter_tools\.', caseSensitive: false), 'flutter_tools.*'),
    (RegExp(r'^scoped_dir', caseSensitive: false), 'scoped_dir*'),
    (RegExp(r'^_mei\d+$', caseSensitive: false), '_MEI*'),
    (
      RegExp(
        r'^\{?[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}\}?(\.[a-z0-9]+)?$',
        caseSensitive: false,
      ),
      '{GUID}',
    ),
    (RegExp(r'\.log$', caseSensitive: false), '*.log'),
    (RegExp(r'^~', caseSensitive: false), '~*'),
    (RegExp(r'^(tmp[0-9a-z]*|.*)\.tmp$', caseSensitive: false), '*.tmp'),
  ];

  /// Owners for families [CleanerItemOrigins] leaves unattributed.
  static String? _familyOwner(String family) => switch (family) {
    'scoped_dir*' => 'Chromium-based app',
    'flutter_tools.*' => 'Flutter',
    _ => null,
  };

  /// The entry's name with run-specific parts (hashes, numbers, dates)
  /// replaced by `*`, so `flutter_tools.a1b2c3d4` and
  /// `flutter_tools.e5f6a7b8` group together.
  static String familyOf(String name, {required bool isDirectory}) {
    for (final (pattern, family) in _families) {
      if (pattern.hasMatch(name)) return family;
    }
    // A hash glued to the end of a word: `cb_file_manager7a46bfca`. After a
    // letter that is not hex, so an all-hex name stays whole.
    var generic = name.replaceAllMapped(
      _gluedHash,
      (m) => _digit.hasMatch(m[0]!) ? '*' : m[0]!,
    );
    // A random last word: `fswatch-probe-02ZPVB`, `shot-SLHsHr`,
    // `vscode-stable-system-x64-kqyert7xz9`.
    generic = generic.replaceAllMapped(_lastWord, (m) {
      final word = m[1]!;
      final mixed = _upper.hasMatch(word) && _lower.hasMatch(word);
      final digits = _digit.hasMatch(word) && _letter.hasMatch(word);
      return mixed || digits ? '*' : word;
    });
    // Hex ids, dates and numbers anywhere else.
    generic = generic.replaceAll(_hexRun, '*');
    generic = generic.replaceAll(_stars, '*');
    return generic == '*' ? '<random name>' : generic;
  }

  static final RegExp _gluedHash = RegExp(
    r'(?<=[g-z_])[0-9a-f]{6,}(?=$|\.)',
    caseSensitive: false,
  );
  static final RegExp _lastWord = RegExp(r'(?<=[-_])([A-Za-z0-9]{5,12})(?=$|\.)');
  static final RegExp _hexRun = RegExp(
    r'(?<![a-z])(?=[0-9a-z._-]*\d)[0-9a-f][0-9a-f._-]{3,}(?![a-z])',
    caseSensitive: false,
  );
  static final RegExp _stars = RegExp(r'\*([._-]?\*)+');
  static final RegExp _digit = RegExp(r'\d');
  static final RegExp _upper = RegExp('[A-Z]');
  static final RegExp _lower = RegExp('[a-z]');
  static final RegExp _letter = RegExp('[A-Za-z]');
}
