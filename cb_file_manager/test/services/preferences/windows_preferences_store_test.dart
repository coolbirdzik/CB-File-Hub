import 'dart:convert';
import 'dart:io';

import 'package:cb_file_manager/services/preferences/windows_preferences_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory root;
  late File file;

  WindowsPreferencesStore store() =>
      WindowsPreferencesStore(file: () async => file);

  setUp(() async {
    root = await Directory.systemTemp.createTemp('cb_prefs_');
    file = File(p.join(root.path, 'shared_preferences.json'));
  });

  tearDown(() => root.delete(recursive: true));

  test('a stale process keeps values another process saved later', () async {
    await file.writeAsString(jsonEncode({'flutter.app_theme': 'dark'}));
    // Both "processes" have loaded the file before either writes.
    final main = store();
    final optionsWindow = store();
    expect(await main.getAll(), {'flutter.app_theme': 'dark'});
    expect(await optionsWindow.getAll(), {'flutter.app_theme': 'dark'});

    expect(await main.setValue('Int', 'flutter.torrent.pageSize', 500), true);
    expect(
      await optionsWindow.setValue(
        'String',
        'flutter.torrent.lastDownloadDirectory',
        r'D:\Downloads',
      ),
      true,
    );

    expect(jsonDecode(await file.readAsString()), {
      'flutter.app_theme': 'dark',
      'flutter.torrent.pageSize': 500,
      'flutter.torrent.lastDownloadDirectory': r'D:\Downloads',
    });
    expect(
      (await main.getAll())['flutter.torrent.lastDownloadDirectory'],
      r'D:\Downloads',
    );
  });

  test('remove and clear only drop their own keys', () async {
    final a = store();
    final b = store();
    await a.setValue('Bool', 'flutter.keep', true);
    await a.setValue('Bool', 'flutter.drop', true);
    await b.setValue('String', 'other.value', 'x');
    expect(await a.remove('flutter.drop'), isTrue);
    expect(await b.getAllWithPrefix(''), {
      'flutter.keep': true,
      'other.value': 'x',
    });
    expect(await b.clear(), isTrue);
    expect(await a.getAllWithPrefix(''), {'other.value': 'x'});
  });

  test('missing file reads as empty and is created on first write', () async {
    final s = store();
    expect(await s.getAll(), isEmpty);
    expect(await s.setValue('Int', 'flutter.n', 1), isTrue);
    expect(jsonDecode(await file.readAsString()), {'flutter.n': 1});
  });

  test('overwrites an existing file and leaves no temp file', () async {
    await file.writeAsString(jsonEncode({'flutter.a': 1}));
    expect(await store().setValue('Int', 'flutter.b', 2), isTrue);
    expect(jsonDecode(await file.readAsString()), {
      'flutter.a': 1,
      'flutter.b': 2,
    });
    expect(File('${file.path}.tmp').existsSync(), isFalse);
  });

  test('a failed write keeps the previous settings', () async {
    final before = jsonEncode({'flutter.app_theme': 'dark'});
    await file.writeAsString(before);
    // A directory where the temp file goes makes the write fail, like a
    // full disk would.
    await Directory('${file.path}.tmp').create();
    final s = store();
    expect(await s.setValue('Int', 'flutter.n', 1), isFalse);
    expect(await file.readAsString(), before);
    expect(await s.getAll(), {'flutter.app_theme': 'dark'});
  });

  test('a corrupt file is set aside and writes work again', () async {
    await file.writeAsString('{"flutter.app_theme": "da');
    final s = store();
    expect(await s.getAll(), isEmpty);
    expect(await s.setValue('String', 'flutter.app_theme', 'light'), isTrue);
    expect(jsonDecode(await file.readAsString()), {
      'flutter.app_theme': 'light',
    });
    final asides = root.listSync().where(
      (e) => p.basename(e.path).contains('.corrupt-'),
    );
    expect(asides, hasLength(1));
  });

  group('migration', () {
    late File current;
    late File renamed;

    WindowsPreferencesStore migratingStore() => WindowsPreferencesStore(
      file: () async => file,
      legacyFiles: () async => [current, renamed],
    );

    setUp(() async {
      current = File(p.join(root.path, 'appdata', 'CB File Hub', 'prefs.json'));
      renamed = File(
        p.join(root.path, 'appdata', 'cb_file_manager', 'prefs.json'),
      );
      await current.parent.create(recursive: true);
      await renamed.parent.create(recursive: true);
    });

    test('copies the AppData file and leaves it in place', () async {
      final old = jsonEncode({
        'flutter.app_theme': 'dark',
        'flutter.theme_onboarding_completed_v1': true,
      });
      await current.writeAsString(old);
      await renamed.writeAsString(jsonEncode({'flutter.app_theme': 'light'}));

      final s = migratingStore();
      expect(await s.getAll(), {
        'flutter.app_theme': 'dark',
        'flutter.theme_onboarding_completed_v1': true,
      });
      expect(jsonDecode(await file.readAsString()), jsonDecode(old));
      expect(await current.readAsString(), old);
    });

    test(
      'falls back to the pre-rename file when the current one is empty',
      () async {
        await current.writeAsString('');
        await renamed.writeAsString(jsonEncode({'flutter.app_theme': 'dark'}));
        expect(await migratingStore().getAll(), {'flutter.app_theme': 'dark'});
      },
    );

    test('does nothing once the Documents file exists', () async {
      await file.writeAsString(jsonEncode({'flutter.app_theme': 'light'}));
      await current.writeAsString(jsonEncode({'flutter.app_theme': 'dark'}));
      expect(await migratingStore().getAll(), {'flutter.app_theme': 'light'});
    });

    test(
      'processes starting together migrate once and keep both writes',
      () async {
        await current.writeAsString(jsonEncode({'flutter.app_theme': 'dark'}));
        final a = migratingStore();
        final b = migratingStore();
        final results = await Future.wait([
          a.setValue('Int', 'flutter.a', 1),
          b.setValue('Int', 'flutter.b', 2),
        ]);
        expect(results, [true, true]);
        expect(jsonDecode(await file.readAsString()), {
          'flutter.app_theme': 'dark',
          'flutter.a': 1,
          'flutter.b': 2,
        });
      },
      // Two stores here stand in for two processes. That only works where a
      // file lock belongs to the handle; POSIX locks belong to the process,
      // so both stores would hold the lock at once.
      skip: Platform.isWindows ? false : 'File locks are per process on POSIX',
    );

    test('a store with an overridden file never reads AppData', () async {
      await current.writeAsString(jsonEncode({'flutter.app_theme': 'dark'}));
      expect(await store().getAll(), isEmpty);
    });
  });
}
