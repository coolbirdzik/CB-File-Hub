import 'dart:convert';
import 'dart:io';

import 'package:flutter_edge_ai_litertlm/src/hook/archive.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('extracts an archive with absolute paths containing spaces', () async {
    final root = Directory.systemTemp.createTempSync('litert archive ');
    addTearDown(() => root.deleteSync(recursive: true));
    final source = Directory('${root.path}/source')..createSync();
    final destination = Directory('${root.path}/destination')..createSync();
    File('${source.path}/library.txt').writeAsStringSync('verified bundle');
    final archive = File('${root.path}/native bundle.tar.gz');
    final tar = Platform.isWindows
        ? '${Platform.environment['SYSTEMROOT']}\\System32\\tar.exe'
        : 'tar';
    final packed = await Process.run(tar, [
      '-czf',
      archive.path,
      '-C',
      source.path,
      'library.txt',
    ]);
    expect(packed.exitCode, 0, reason: '${packed.stderr}');

    final result = await extractNativeArchive(archive, destination);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect(
      File('${destination.path}/library.txt').readAsStringSync(),
      'verified bundle',
    );

    if (!Platform.isWindows) return;
    // Exercise executable lookup in a child Dart process: changing the
    // environment passed to Process.run alone cannot change Windows lookup.
    final shadowBin = Directory('${root.path}/shadow bin')..createSync();
    File(
      '${Platform.environment['SYSTEMROOT']}\\System32\\where.exe',
    ).copySync('${shadowBin.path}/tar.exe');
    final childDestination = Directory('${root.path}/child destination')
      ..createSync();
    final script = File('${root.path}/extract.dart')
      ..writeAsStringSync('''
import 'dart:io';
import 'package:flutter_edge_ai_litertlm/src/hook/archive.dart';
Future<void> main(List<String> args) async {
  final result = await extractNativeArchive(File(args[0]), Directory(args[1]));
  stderr.write(result.stderr);
  exitCode = result.exitCode;
}
''');
    final packageConfig = File('.dart_tool/package_config.json').absolute;
    final packages = jsonDecode(packageConfig.readAsStringSync()) as Map;
    final flutterPackage = (packages['packages'] as List)
        .cast<Map>()
        .singleWhere((package) => package['name'] == 'flutter');
    final flutterRoot = Directory.fromUri(
      packageConfig.uri.resolve(flutterPackage['rootUri'] as String),
    );
    final dart = flutterRoot.uri.resolve(
      '../../bin/cache/dart-sdk/bin/dart.exe',
    );
    final child = await Process.run(
      dart.toFilePath(),
      [
        '--packages=${File('.dart_tool/package_config.json').absolute.path}',
        script.path,
        archive.path,
        childDestination.path,
      ],
      environment: {
        'PATH': '${shadowBin.path};${Platform.environment['PATH']}',
      },
    );
    expect(child.exitCode, 0, reason: '${child.stdout}\n${child.stderr}');
    expect(
      File('${childDestination.path}/library.txt').readAsStringSync(),
      'verified bundle',
    );
  });
}
