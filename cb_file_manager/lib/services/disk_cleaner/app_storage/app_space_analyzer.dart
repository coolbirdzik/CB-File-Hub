import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path/path.dart' as p;

import '../../app_insights/app_insights_models.dart';
import '../../app_insights/app_leftover_finder.dart';
import '../../app_insights/posix_app_inventory.dart';
import '../../app_insights/posix_app_leftover_finder.dart';
import '../editor_storage/editor_root_sizes.dart';
import '../editor_storage/editor_storage_analyzer.dart';
import '../editor_storage/editor_storage_models.dart';
import 'app_space_models.dart';
import 'chromium_layout.dart';
import 'running_processes.dart';
import '../cleaner_xcode_cache.dart';
import '../storage_path_context.dart';

/// Where the current user's per-app folders are.
class AppSpaceEnvironment {
  /// `macos`, `windows` or `linux`.
  final String operatingSystem;
  final String home;
  final String? appData;
  final String? localAppData;
  final String? xdgConfig;
  final String? xdgData;
  final String? xdgCache;

  const AppSpaceEnvironment({
    required this.operatingSystem,
    required this.home,
    this.appData,
    this.localAppData,
    this.xdgConfig,
    this.xdgData,
    this.xdgCache,
  });

  static AppSpaceEnvironment? current() {
    final env = Platform.environment;
    final os = Platform.operatingSystem;
    final home = Platform.isWindows ? env['USERPROFILE'] : env['HOME'];
    if (home == null || home.isEmpty) return null;
    if (os != 'macos' && os != 'linux' && os != 'windows') return null;
    String? absolute(String key) {
      final value = env[key];
      return value != null && value.startsWith('/') ? value : null;
    }

    return AppSpaceEnvironment(
      operatingSystem: os,
      home: home,
      appData: env['APPDATA'],
      localAppData: env['LOCALAPPDATA'],
      xdgConfig: absolute('XDG_CONFIG_HOME'),
      xdgData: absolute('XDG_DATA_HOME'),
      xdgCache: absolute('XDG_CACHE_HOME'),
    );
  }

  // The OS selects the app layout; the home path selects its filesystem syntax.
  // This also permits exercising another OS's layout in a local fixture.
  p.Context get path => storagePathContext(home);

  EditorStorageEnvironment get editor => EditorStorageEnvironment(
    operatingSystem: operatingSystem,
    home: home,
    appData: appData,
  );
}

/// What a base folder's children are, before looking inside them.
enum _Base {
  appSupport,
  caches,
  logs,
  containers,
  groupContainers,
  webData,
  savedState,
  config,
  data,
  cache,
  flatpak,
  roaming,
  local,
  localLow,
  packages,
}

/// Measures, per installed app, what it keeps on disk and what of that can
/// go: its bundle or install folder, caches, logs, crash dumps, web storage
/// and the rest of its data. VS Code family editors also get their
/// extensions and workspaces ([EditorStorageAnalyzer]).
///
/// Folders are attributed to apps by the same rules the Leftovers page uses
/// ([PosixAppOwnership], [AppTokenIndex]); folders with no installed app are
/// left to that page. What is safe follows the folder layout, not the app
/// name: Chromium caches, old logs and crash dumps are checked; a whole
/// `Caches/<app>` folder is offered unchecked; documents, containers, web
/// storage and shared vendor data are only shown. Nothing is offered for an
/// app that is running.
///
/// Xcode is the one app with its own layout: it keeps its data under
/// `~/Library/Developer` and in `com.apple.dt.*` folders, which the name rules
/// treat as macOS itself ([_planXcodeDeveloper]). Like the Developer section
/// of macOS Storage settings, its data can be cleaned while it is open, so it
/// never counts as running.
///
/// Only reads. Every folder is sized in one [EditorRootSizer] walk, in
/// chunks so [analyze] can report progress.
class AppSpaceAnalyzer {
  /// Logs, crash dumps and downloads younger than this may be in use.
  static const minAge = Duration(days: 1);

  /// Beyond this many entries a cache or logs folder is offered whole.
  static const _maxContentRows = 200;

  /// Windows folders shared by many apps or by Windows itself.
  static const _windowsShared = {
    'microsoft',
    'packages',
    'temp',
    'programs',
    'crashdumps',
    'd3dscache',
    'connecteddevicesplatform',
    'comms',
    'publishers',
    'placesdb',
    'virtualstore',
    'history',
    'iconcache.db',
    'nvidia',
    'nvidia corporation',
    'squirreltemp',
  };

  final AppSpaceEnvironment environment;
  final List<InstalledAppInfo> apps;
  final RunningProcesses processes;
  final EditorRootSizer sizer;
  final DateTime Function() now;
  final bool Function(int pid) isProcessAlive;

  /// Other filesystems mounted below the home folder or an app bundle, such
  /// as Xcode's `~/Library/Developer/CoreDevice/DeviceFS` (the connected
  /// devices): walking one can block for minutes, and its bytes are not on
  /// this disk. Never sized.
  final Set<String> mountPoints;

  AppSpaceAnalyzer({
    required this.environment,
    required this.apps,
    required this.processes,
    EditorRootSizer? sizer,
    DateTime Function()? now,
    bool Function(int pid)? isProcessAlive,
    Set<String>? mountPoints,
  }) : sizer = sizer ?? editorRootSizes,
       now = now ?? DateTime.now,
       isProcessAlive =
           isProcessAlive ?? EditorStorageAnalyzer.defaultProcessAlive,
       mountPoints =
           mountPoints ?? systemMountPoints(environment.operatingSystem);

  /// Mount points from `mount`, except the root filesystem. Empty on
  /// Windows or when `mount` cannot run.
  static Set<String> systemMountPoints(String operatingSystem) {
    if (operatingSystem != 'macos' && operatingSystem != 'linux') {
      return const {};
    }
    try {
      final result = Process.runSync('mount', const []);
      if (result.exitCode != 0) return const {};
      return parseMountPoints('${result.stdout}');
    } on ProcessException {
      return const {};
    }
  }

  /// `device on /path (options)` on macOS, `device on /path type fs
  /// (options)` on Linux.
  @visibleForTesting
  static Set<String> parseMountPoints(String mountOutput) {
    final line = RegExp(r' on (/.*?)(?: type \S+)? \([^()]*\)$');
    return {
      for (final text in mountOutput.split('\n'))
        if (line.firstMatch(text.trimRight())?.group(1) case final path?
            when path != '/')
          path,
    };
  }

  late final Set<String> _mountKeys = {
    for (final mount in mountPoints) _key(mount),
  };

  /// [path] itself, or, when another filesystem is mounted inside it, its
  /// contents around that mount.
  Iterable<String> _withoutMounts(String path) sync* {
    if (_mountKeys.isEmpty) {
      yield path;
      return;
    }
    final key = _key(path);
    if (_mountKeys.contains(key)) return;
    if (!_mountKeys.any((mount) => _path.isWithin(key, mount))) {
      yield path;
      return;
    }
    for (final child in _list(path)) {
      yield* _withoutMounts(child.path);
    }
  }

  p.Context get _path => environment.path;

  /// Every installed copy (`Xcode.app`, `Xcode-beta.app`): they share one set
  /// of data folders, which the first copy shows.
  late final List<InstalledAppInfo> _xcodes =
      environment.operatingSystem == 'macos'
      ? [
          for (final app in apps)
            if (app.packageFamilyName?.toLowerCase() == 'com.apple.dt.xcode')
              app,
        ]
      : const [];

  /// [onPartial] receives the report as it fills in: after the first chunk,
  /// then at most once per [partialInterval], always once the data folders
  /// are sized. Data folders are sized before the app bundles (those hold
  /// the most files: Xcode alone has hundreds of thousands), so the list
  /// shows early and the bundle sizes follow.
  Future<AppSpaceReport> analyze({
    void Function(int done, int total)? onProgress,
    void Function(AppSpaceReport partial)? onPartial,
    int chunkSize = 48,
    Duration partialInterval = const Duration(milliseconds: 400),
  }) async {
    final editors = await EditorStorageAnalyzer(
      environment: environment.editor,
      sizer: sizer,
      now: now,
      isProcessAlive: isProcessAlive,
    ).analyze();
    final editorRoots = {
      for (final report in editors)
        if (report.dataRoot case final root?) _key(root): report,
    };

    final plans = <String, _AppPlan>{};
    final roots = <String>[];
    _AppPlan planFor(InstalledAppInfo app) => plans.putIfAbsent(
      app.id,
      () => _AppPlan(
        app,
        !_xcodes.contains(app) &&
            processes.runs(app, installExecutables: _installExecutables(app)),
      ),
    );
    void add(
      _AppPlan plan,
      String path,
      AppSpaceKind kind, {
      AppSpaceTier tier = AppSpaceTier.review,
      AppCleanKind? cleanGroup,
      String? label,
    }) {
      for (final part in _withoutMounts(path)) {
        roots.add(part);
        plan.items.add(
          _Item(
            part,
            kind,
            tier,
            roots.length - 1,
            cleanGroup,
            part == path ? label : null,
          ),
        );
      }
    }

    final ownership = PosixAppOwnership(apps);
    final names = AppTokenIndex(apps);
    final attachedEditors = <EditorStorageReport>{};
    for (final (base, basePath) in _bases()) {
      for (final child in _list(basePath)) {
        if (!child.isDirectory && base != _Base.savedState) continue;
        if (child.name.startsWith('.')) continue;
        final owner = _owner(base, child.name, ownership, names);
        final app = owner.app;
        if (app == null) continue;
        final plan = planFor(app);
        final editor = editorRoots[_key(child.path)];
        if (editor != null) {
          plan.editor ??= editor;
          attachedEditors.add(editor);
          continue;
        }
        if (owner.kind == AppFolderOwnerKind.vendor ||
            base == _Base.groupContainers) {
          add(plan, child.path, AppSpaceKind.sharedData);
          continue;
        }
        _planFolder(plan, base, child, add);
      }
    }

    if (_xcodes.isNotEmpty) _planXcodeDeveloper(planFor(_xcodes.first), add);

    // Editors whose data folder belongs to no listed app still show.
    for (final editor in editors) {
      if (attachedEditors.contains(editor)) continue;
      final match = apps.where(
        (app) =>
            names.matchProductName(editor.editor.dataFolder) == app ||
            app.displayName.toLowerCase() == editor.editor.name.toLowerCase(),
      );
      final app = match.isNotEmpty
          ? match.first
          : InstalledAppInfo(
              id: 'editor:${editor.editor.dataFolder}',
              displayName: editor.editor.name,
              source: InstalledAppSource.executable,
            );
      planFor(app).editor ??= editor;
    }

    // Bundles last: they are the slowest to walk.
    final dataRoots = roots.length;
    final installs = <String>{};
    for (final app in apps) {
      // Commands on PATH and packages have no folder of their own.
      if (app.source == InstalledAppSource.executable) continue;
      final install = app.installLocation;
      if (install == null ||
          install.isEmpty ||
          !installs.add(_key(install)) ||
          !_isDirectory(install)) {
        continue;
      }
      // Windows lists system components under the Windows folder.
      if (environment.operatingSystem == 'windows' &&
          install.toLowerCase().contains(r'\windows\')) {
        continue;
      }
      add(planFor(app), install, AppSpaceKind.install);
    }

    final sizes = <EditorRootSize>[];
    AppSpaceReport report({required bool complete}) => AppSpaceReport(
      entries: [
        for (final plan in plans.values)
          if (plan.build(sizes) case final entry when entry.totalBytes > 0)
            entry,
      ]..sort((a, b) => b.totalBytes.compareTo(a.totalBytes)),
      generatedAt: now(),
      complete: complete,
    );

    // Null until the first partial, which goes out after the first chunk.
    Stopwatch? sinceLastPartial;
    void sendPartial() {
      sinceLastPartial = Stopwatch()..start();
      onPartial?.call(report(complete: false));
    }

    Future<void> sizeUpTo(int limit) async {
      while (sizes.length < limit) {
        final end = (sizes.length + chunkSize).clamp(0, limit);
        sizes.addAll(await sizer(roots.sublist(sizes.length, end)));
        onProgress?.call(sizes.length, roots.length);
        // The data folders' last chunk always reports; the full report
        // follows the bundles' last one.
        if (sizes.length == limit) {
          if (limit == dataRoots && limit < roots.length) sendPartial();
        } else if (sinceLastPartial == null ||
            sinceLastPartial!.elapsed >= partialInterval) {
          sendPartial();
        }
      }
    }

    onProgress?.call(0, roots.length);
    await sizeUpTo(dataRoots);
    await sizeUpTo(roots.length);
    return report(complete: true);
  }

  List<(_Base, String)> _bases() {
    final home = environment.home;
    final path = _path;
    switch (environment.operatingSystem) {
      case 'macos':
        final library = path.join(home, 'Library');
        return [
          (_Base.appSupport, path.join(library, 'Application Support')),
          (_Base.caches, path.join(library, 'Caches')),
          (_Base.logs, path.join(library, 'Logs')),
          (_Base.containers, path.join(library, 'Containers')),
          (_Base.groupContainers, path.join(library, 'Group Containers')),
          (_Base.webData, path.join(library, 'HTTPStorages')),
          (_Base.webData, path.join(library, 'WebKit')),
          (_Base.savedState, path.join(library, 'Saved Application State')),
        ];
      case 'linux':
        return [
          (_Base.config, environment.xdgConfig ?? path.join(home, '.config')),
          (
            _Base.data,
            environment.xdgData ?? path.join(home, '.local', 'share'),
          ),
          (_Base.cache, environment.xdgCache ?? path.join(home, '.cache')),
          (_Base.flatpak, path.join(home, '.var', 'app')),
        ];
      case 'windows':
        final local = environment.localAppData;
        return [
          if (environment.appData case final roaming?) (_Base.roaming, roaming),
          if (local != null) ...[
            (_Base.local, local),
            (_Base.localLow, path.join(path.dirname(local), 'LocalLow')),
            (_Base.packages, path.join(local, 'Packages')),
          ],
        ];
    }
    return const [];
  }

  AppFolderOwner _owner(
    _Base base,
    String name,
    PosixAppOwnership ownership,
    AppTokenIndex names,
  ) {
    InstalledAppInfo? byId(String id) {
      final lower = id.toLowerCase();
      for (final app in apps) {
        if (app.packageFamilyName?.toLowerCase() == lower) return app;
      }
      return null;
    }

    AppFolderOwner app(InstalledAppInfo? match) => match == null
        ? AppFolderOwner.none
        : AppFolderOwner(AppFolderOwnerKind.app, match);

    if (_xcodes.isNotEmpty && _isXcodeFolder(base, name)) {
      return app(_xcodes.first);
    }
    switch (base) {
      case _Base.appSupport:
      case _Base.logs:
      case _Base.webData:
        return ownership.of(AppLeftoverLocation.macApplicationSupport, name);
      case _Base.caches:
        return ownership.of(AppLeftoverLocation.macCaches, name);
      case _Base.savedState:
        if (!name.endsWith('.savedState')) return AppFolderOwner.none;
        return ownership.of(
          AppLeftoverLocation.macApplicationSupport,
          name.substring(0, name.length - '.savedState'.length),
        );
      case _Base.containers:
        return ownership.of(AppLeftoverLocation.macContainers, name);
      case _Base.groupContainers:
        return ownership.of(AppLeftoverLocation.macGroupContainers, name);
      case _Base.config:
        return ownership.of(AppLeftoverLocation.linuxConfig, name);
      case _Base.data:
        return ownership.of(AppLeftoverLocation.linuxData, name);
      case _Base.cache:
        return ownership.of(AppLeftoverLocation.linuxCache, name);
      case _Base.flatpak:
      case _Base.packages:
        return app(byId(name));
      case _Base.roaming:
      case _Base.local:
      case _Base.localLow:
        if (_windowsShared.contains(name.toLowerCase())) {
          return AppFolderOwner.system;
        }
        return app(names.matchProductName(name));
    }
  }

  /// Apple's developer tools, which [PosixAppOwnership] reports as macOS.
  static bool _isXcodeFolder(_Base base, String name) => switch (base) {
    _Base.logs =>
      name == 'CoreSimulator' || name.toLowerCase().startsWith('com.apple.dt.'),
    _Base.appSupport ||
    _Base.caches ||
    _Base.webData ||
    _Base.savedState ||
    _Base.containers => name.toLowerCase().startsWith('com.apple.dt.'),
    _ => false,
  };

  /// `~/Library/Developer`: the rows of the Developer section in macOS Storage
  /// settings, each its own opt-in group. Simulators and everything else are
  /// only shown.
  void _planXcodeDeveloper(_AppPlan plan, _AddItem add) {
    final path = _path;
    final developer = path.join(environment.home, 'Library', 'Developer');
    final xcode = path.join(developer, 'Xcode');
    Iterable<_Entry> visible(String parent) =>
        _list(parent).where((entry) => !entry.name.startsWith('.'));
    Iterable<_Entry> folders(String parent) =>
        visible(parent).where((entry) => entry.isDirectory);

    void offer(
      _Entry entry,
      AppSpaceKind kind,
      AppCleanKind group, {
      String? label,
    }) => add(
      plan,
      entry.path,
      kind,
      tier: AppSpaceTier.optional,
      cleanGroup: group,
      label: label ?? entry.name,
    );

    final rows = <String, (AppSpaceKind, AppCleanKind)>{
      for (final platform in CleanerXcodeCache.deviceSupportPlatforms)
        '$platform DeviceSupport': (
          AppSpaceKind.cache,
          AppCleanKind.xcodeDeviceSupport,
        ),
      'DerivedData': (AppSpaceKind.cache, AppCleanKind.xcodeDerivedData),
      'DocumentationCache': (
        AppSpaceKind.cache,
        AppCleanKind.xcodeDocumentationCache,
      ),
      'DeviceLogs': (AppSpaceKind.logs, AppCleanKind.xcodeOldLogs),
      for (final platform in CleanerXcodeCache.deviceSupportPlatforms)
        '$platform Device Logs': (AppSpaceKind.logs, AppCleanKind.xcodeOldLogs),
    };
    for (final child in folders(xcode)) {
      if (child.name == 'Archives') {
        // `Archives/<date>/<name>.xcarchive`: one row per archive.
        for (final day in folders(child.path)) {
          for (final archive in folders(day.path)) {
            offer(
              archive,
              AppSpaceKind.userData,
              AppCleanKind.xcodeArchives,
              label: path.basenameWithoutExtension(archive.name),
            );
          }
        }
      } else if (rows[child.name] case (final kind, final group)) {
        for (final entry in visible(child.path)) {
          offer(
            entry,
            kind,
            group,
            label: group == AppCleanKind.xcodeDerivedData
                ? _derivedDataLabel(entry)
                : null,
          );
        }
      } else {
        add(plan, child.path, AppSpaceKind.userData);
      }
    }

    final simulator = path.join(developer, 'CoreSimulator');
    for (final child in folders(simulator)) {
      add(
        plan,
        child.path,
        child.name == 'Caches' ? AppSpaceKind.cache : AppSpaceKind.userData,
        tier: child.name == 'Caches'
            ? AppSpaceTier.optional
            : AppSpaceTier.review,
      );
    }

    final docSets = path.join(developer, 'Shared', 'Documentation', 'DocSets');
    for (final entry in visible(docSets)) {
      offer(
        entry,
        AppSpaceKind.cache,
        AppCleanKind.xcodeOldDocumentationDownloads,
      );
    }
    for (final tool in folders(developer)) {
      if (!const {'Xcode', 'CoreSimulator', 'Shared'}.contains(tool.name)) {
        add(plan, tool.path, AppSpaceKind.userData);
      }
    }
  }

  /// `Runner · ~/Code/app/ios` from the folder's `info.plist`: most Flutter
  /// projects are called Runner, and the folder name ends in a hash.
  String _derivedDataLabel(_Entry entry) {
    final path = _path;
    String? workspace;
    try {
      workspace = parseXmlPlistStrings(
        File(path.join(entry.path, 'info.plist')).readAsStringSync(),
      )['WorkspacePath'];
    } on FileSystemException {
      // Shared caches have none.
    } on FormatException {
      // A binary property list.
    }
    // Without a workspace the hash is all that tells two Runners apart.
    if (workspace == null || workspace.isEmpty) return entry.name;
    final name = entry.name.replaceFirst(RegExp(r'-[a-z]{20,}$'), '');
    final folder = path.dirname(workspace);
    final shown = path.isWithin(environment.home, folder)
        ? '~/${path.relative(folder, from: environment.home)}'
        : folder;
    return '$name · $shown';
  }

  void _planFolder(_AppPlan plan, _Base base, _Entry folder, _AddItem add) {
    // While the app runs it may hold or rewrite any of this.
    final cacheTier = plan.running
        ? AppSpaceTier.review
        : AppSpaceTier.optional;
    switch (base) {
      case _Base.caches:
      case _Base.cache:
        _addContents(plan, folder, AppSpaceKind.cache, cacheTier, add);
      case _Base.logs:
        _addContents(plan, folder, AppSpaceKind.logs, cacheTier, add);
      case _Base.webData:
        add(plan, folder.path, AppSpaceKind.webStorage);
      case _Base.savedState:
        add(plan, folder.path, AppSpaceKind.settings);
      case _Base.groupContainers:
        add(plan, folder.path, AppSpaceKind.sharedData);
      case _Base.containers:
        _planContainer(plan, folder.path, cacheTier, add);
      case _Base.flatpak:
      case _Base.packages:
        // `~/.var/app/<id>/cache`, `Packages/<family>/LocalCache`.
        for (final child in _list(folder.path)) {
          final lower = child.name.toLowerCase();
          final isCache =
              lower == 'cache' || lower == 'localcache' || lower == 'tempstate';
          add(
            plan,
            child.path,
            isCache ? AppSpaceKind.cache : AppSpaceKind.userData,
            tier: isCache ? cacheTier : AppSpaceTier.review,
          );
        }
      case _Base.appSupport:
      case _Base.config:
      case _Base.data:
      case _Base.roaming:
      case _Base.local:
      case _Base.localLow:
        final children = _list(folder.path).toList();
        if (ChromiumLayout.matches(children.map((c) => c.name))) {
          _planChromium(plan, children, add);
          return;
        }
        final rest = base == _Base.config
            ? AppSpaceKind.settings
            : AppSpaceKind.userData;
        final caches = children.where(
          (c) => c.isDirectory && _isCacheName(c.name),
        );
        if (caches.isEmpty) {
          add(plan, folder.path, rest);
          return;
        }
        // Children one by one, so the cache folder is sized on its own.
        for (final child in children) {
          final isCache = child.isDirectory && _isCacheName(child.name);
          add(
            plan,
            child.path,
            isCache ? AppSpaceKind.cache : rest,
            tier: isCache ? cacheTier : AppSpaceTier.review,
          );
        }
    }
  }

  /// One row per entry of a cache or logs folder, so each can be picked. A
  /// folder holding a great many keeps one row.
  void _addContents(
    _AppPlan plan,
    _Entry folder,
    AppSpaceKind kind,
    AppSpaceTier tier,
    _AddItem add,
  ) {
    final children = _list(folder.path).toList();
    if (children.isEmpty || children.length > _maxContentRows) {
      add(plan, folder.path, kind, tier: tier);
      return;
    }
    for (final child in children) {
      add(
        plan,
        child.path,
        kind,
        tier: tier,
        label: '${folder.name}/${child.name}',
      );
    }
  }

  static bool _isCacheName(String name) {
    final lower = name.toLowerCase();
    return lower == 'cache' || lower == 'caches';
  }

  /// `Containers/<id>/Data/Library/Caches` is the app's cache; the rest of
  /// the container (documents, preferences, databases) is user data.
  void _planContainer(
    _AppPlan plan,
    String container,
    AppSpaceTier cacheTier,
    _AddItem add,
  ) {
    final path = _path;
    final library = path.join(container, 'Data', 'Library');
    final caches = path.join(library, 'Caches');
    if (!_isDirectory(caches)) {
      add(plan, container, AppSpaceKind.userData);
      return;
    }
    for (final child in _list(container)) {
      if (child.name != 'Data') add(plan, child.path, AppSpaceKind.userData);
    }
    for (final child in _list(path.join(container, 'Data'))) {
      if (child.name != 'Library') add(plan, child.path, AppSpaceKind.userData);
    }
    for (final child in _list(library)) {
      if (child.name != 'Caches') add(plan, child.path, AppSpaceKind.userData);
    }
    _addContents(
      plan,
      _Entry(caches, path.basename(caches), true),
      AppSpaceKind.cache,
      cacheTier,
      add,
    );
  }

  /// The same rules as the editors' data folder: caches go when the app is
  /// closed; logs except the newest session, crash dumps and VSIX downloads
  /// once a day old; web storage and everything else stays.
  void _planChromium(_AppPlan plan, List<_Entry> children, _AddItem add) {
    final cutoff = now().subtract(minAge);
    bool old(_Entry entry) {
      final modified = entry.modified();
      return modified != null && !modified.isAfter(cutoff);
    }

    void aged(String folder, AppSpaceKind kind, {bool keepNewest = false}) {
      final entries = _list(folder).toList()
        ..sort((a, b) => a.name.compareTo(b.name));
      for (var i = 0; i < entries.length; i++) {
        final newest = keepNewest && i == entries.length - 1;
        add(
          plan,
          entries[i].path,
          kind,
          tier: !newest && old(entries[i])
              ? AppSpaceTier.safe
              : AppSpaceTier.review,
        );
      }
    }

    for (final child in children) {
      final lower = child.name.toLowerCase();
      if (child.isDirectory && ChromiumLayout.cacheFolders.contains(lower)) {
        add(
          plan,
          child.path,
          AppSpaceKind.cache,
          tier: plan.running ? AppSpaceTier.review : AppSpaceTier.safe,
        );
      } else if (child.isDirectory && lower == 'logs') {
        aged(child.path, AppSpaceKind.logs, keepNewest: true);
      } else if (child.isDirectory && lower == 'cachedextensionvsixs') {
        aged(child.path, AppSpaceKind.extensionDownloads);
      } else if (child.isDirectory && lower == 'crashpad') {
        for (final entry in _list(child.path)) {
          final reports = ChromiumLayout.crashReportFolders.contains(
            entry.name.toLowerCase(),
          );
          if (!(entry.isDirectory && reports)) {
            add(plan, entry.path, AppSpaceKind.crashReports);
            continue;
          }
          for (final dump in _list(entry.path)) {
            add(
              plan,
              dump.path,
              AppSpaceKind.crashReports,
              tier:
                  !dump.isDirectory &&
                      dump.name.toLowerCase().endsWith('.dmp') &&
                      old(dump)
                  ? AppSpaceTier.safe
                  : AppSpaceTier.review,
            );
          }
        }
      } else if (ChromiumLayout.webStorageFolders.contains(lower)) {
        add(plan, child.path, AppSpaceKind.webStorage);
      } else {
        add(plan, child.path, AppSpaceKind.userData);
      }
    }
  }

  /// `.exe` files at the top of a Windows app's install folder.
  List<String> _installExecutables(InstalledAppInfo app) {
    final install = app.installLocation;
    if (environment.operatingSystem != 'windows' ||
        install == null ||
        install.isEmpty) {
      return const [];
    }
    return [
      for (final entry in _list(install))
        if (!entry.isDirectory && entry.name.toLowerCase().endsWith('.exe'))
          entry.path,
    ];
  }

  String _key(String path) => environment.operatingSystem == 'linux'
      ? _path.normalize(path)
      : _path.normalize(path).toLowerCase();

  static bool _isDirectory(String path) =>
      FileSystemEntity.isDirectorySync(path);

  Iterable<_Entry> _list(String folder) sync* {
    final List<FileSystemEntity> entities;
    try {
      entities = Directory(folder).listSync(followLinks: false);
    } on FileSystemException {
      return;
    }
    for (final entity in entities) {
      yield _Entry(
        entity.path,
        _path.basename(entity.path),
        entity is Directory,
      );
    }
  }
}

typedef _AddItem =
    void Function(
      _AppPlan plan,
      String path,
      AppSpaceKind kind, {
      AppSpaceTier tier,
      AppCleanKind? cleanGroup,
      String? label,
    });

class _Entry {
  final String path;
  final String name;
  final bool isDirectory;

  const _Entry(this.path, this.name, this.isDirectory);

  DateTime? modified() {
    try {
      return FileStat.statSync(path).modified;
    } on FileSystemException {
      return null;
    }
  }
}

class _Item {
  final String path;
  final AppSpaceKind kind;
  final AppSpaceTier tier;
  final int root;
  final AppCleanKind? cleanGroup;
  final String? label;

  const _Item(
    this.path,
    this.kind,
    this.tier,
    this.root,
    this.cleanGroup,
    this.label,
  );
}

class _AppPlan {
  final InstalledAppInfo app;
  final bool running;
  final items = <_Item>[];
  EditorStorageReport? editor;

  _AppPlan(this.app, this.running);

  AppSpaceEntry build(List<EditorRootSize> sizes) => AppSpaceEntry(
    app: app,
    isRunning: running || (editor?.isRunning ?? false),
    items: [
      for (final item in items)
        if (item.root < sizes.length && sizes[item.root].exists)
          AppSpaceItem(
            path: item.path,
            kind: item.kind,
            tier: item.tier,
            bytes: sizes[item.root].bytes,
            cleanGroup: item.cleanGroup,
            label: item.label,
          ),
    ]..sort((a, b) => b.bytes.compareTo(a.bytes)),
    editor: editor,
    unreadable:
        items
            .where((item) => item.root < sizes.length)
            .fold<int>(0, (sum, item) => sum + sizes[item.root].unreadable) +
        (editor?.unreadable ?? 0),
  );
}
