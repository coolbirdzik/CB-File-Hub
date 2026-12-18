import 'dart:convert';
import 'dart:io';

import 'package:cb_file_manager/models/database/network_credentials.dart';
import 'package:cb_file_manager/services/network_browsing/network_service_registry.dart';
import 'package:cb_file_manager/services/network_browsing/pc_link_service.dart';
import 'package:cb_file_manager/services/pc_link/adb_reverse_manager.dart';
import 'package:cb_file_manager/services/pc_link/pc_link_discovery.dart';
import 'package:cb_file_manager/services/pc_link/pc_link_host.dart';
import 'package:cb_file_manager/services/quest/quest_platform.dart';
import 'package:cb_file_manager/services/pc_link/pc_link_protocol.dart';
import 'package:cb_file_manager/services/pc_link/pc_link_server.dart';
import 'package:cb_file_manager/services/pc_link/pc_link_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory temp;
  late Directory shared;
  late PcLinkServer server;
  late int port;
  var now = DateTime(2026, 12, 12);
  const pin = '123456';
  final videoBytes = List<int>.generate(1000, (i) => i % 251);

  String root() => '#network/PC/${Uri.encodeComponent('127.0.0.1:$port')}';

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('pc_link_test');
    shared = await Directory(p.join(temp.path, 'Movies')).create();
    await Directory(p.join(shared.path, 'sub')).create();
    await File(p.join(shared.path, 'sub', 'note.txt')).writeAsString('hello');
    await File(p.join(shared.path, 'clip.mkv')).writeAsBytes(videoBytes);
    await File(p.join(temp.path, 'secret.txt')).writeAsString('secret');
    now = DateTime(2026, 12, 12);
    server = PcLinkServer(
      info: () => const PcLinkInfo(id: 'pc-1', name: 'Desk'),
      pin: () => pin,
      shares: () => PcLinkShare.withUniqueNames([shared.path]),
      clock: () => now,
    );
    port = await server.start();
  });

  tearDown(() async {
    await server.stop();
    await temp.delete(recursive: true);
  });

  Future<HttpClientResponse> get(
    String path, {
    Map<String, String>? headers,
    String method = 'GET',
  }) async {
    final client = HttpClient();
    final request = await client.openUrl(
      method,
      Uri.parse('http://127.0.0.1:$port$path'),
    );
    headers?.forEach(request.headers.set);
    final response = await request.close();
    client.close();
    return response;
  }

  Future<PcLinkService> connected() async {
    final service = PcLinkService();
    final result = await service.connect(
      host: '127.0.0.1',
      username: 'pc-1',
      password: pin,
      port: port,
    );
    expect(result.success, isTrue, reason: result.errorMessage);
    return service;
  }

  test('info answers without a PIN', () async {
    final info = await PcLinkService.probe(port: port);
    expect(info.id, 'pc-1');
    expect(info.name, 'Desk');
  });

  test('probe reports a closed port as unreachable', () async {
    final closed = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final closedPort = closed.port;
    await closed.close();
    await expectLater(
      PcLinkService.probe(port: closedPort),
      throwsA(
        isA<PcLinkException>().having(
          (e) => e.failure,
          'failure',
          PcLinkConnectFailure.unreachable,
        ),
      ),
    );
  });

  test('connect rejects a wrong PIN', () async {
    final result = await PcLinkService().connect(
      host: '127.0.0.1',
      username: 'pc-1',
      password: '000000',
      port: port,
    );
    expect(result.success, isFalse);
    expect(result.errorMessage, PcLinkConnectFailure.wrongPin.name);
  });

  test('lists shares, folders and files with metadata', () async {
    final service = await connected();
    final top = await service.listDirectory(root());
    expect(top.map((e) => e.path), ['${root()}/Movies']);
    expect(top.single, isA<Directory>());

    final movies = await service.listDirectory('${root()}/Movies');
    expect(movies.map((e) => p.posix.basename(e.path)), ['sub', 'clip.mkv']);
    expect(movies.first, isA<Directory>());
    final meta = service.getMeta('${root()}/Movies/clip.mkv')!;
    expect(meta.size, 1000);
    expect(service.getMeta('${root()}/Movies/sub')!.size, -1);
  });

  test('stream URL serves byte ranges', () async {
    final service = await connected();
    final url = service.streamUrl('${root()}/Movies/clip.mkv');
    final client = HttpClient();
    final request = await client.getUrl(url);
    request.headers.set(HttpHeaders.rangeHeader, 'bytes=10-19');
    final response = await request.close();
    final body = await response.expand((c) => c).toList();
    client.close();
    expect(response.statusCode, HttpStatus.partialContent);
    expect(
      response.headers.value(HttpHeaders.contentRangeHeader),
      'bytes 10-19/1000',
    );
    expect(body, videoBytes.sublist(10, 20));
  });

  test('HEAD gives the size without a body', () async {
    final response = await get(
      '$pcLinkApiPrefix/file/Movies/clip.mkv',
      headers: {'authorization': 'Bearer $pin'},
      method: 'HEAD',
    );
    expect(response.statusCode, HttpStatus.ok);
    expect(response.contentLength, 1000);
    expect(await response.expand((c) => c).toList(), isEmpty);
  });

  test('downloads a file with progress', () async {
    final service = await connected();
    final target = p.join(temp.path, 'out', 'note.txt');
    final progress = <double>[];
    await service.getFileWithProgress(
      '${root()}/Movies/sub/note.txt',
      target,
      progress.add,
    );
    expect(await File(target).readAsString(), 'hello');
    expect(progress.last, 1);
  });

  test('nothing outside the shares is reachable', () async {
    final auth = {'authorization': 'Bearer $pin'};
    for (final path in [
      '$pcLinkApiPrefix/list?path=${Uri.encodeQueryComponent('/Movies/../..')}',
      '$pcLinkApiPrefix/list?path=${Uri.encodeQueryComponent(r'/Movies/..\..')}',
    ]) {
      final response = await get(path, headers: auth);
      expect(response.statusCode, HttpStatus.forbidden, reason: path);
    }
    for (final path in [
      '$pcLinkApiPrefix/file/Movies/..%2Fsecret.txt',
      '$pcLinkApiPrefix/file/Movies/..%5Csecret.txt',
      '$pcLinkApiPrefix/file/Other/secret.txt',
      '$pcLinkApiPrefix/file/secret.txt',
    ]) {
      final response = await get(path, headers: auth);
      expect(response.statusCode, HttpStatus.notFound, reason: path);
    }
  });

  test('locks out after repeated wrong PINs', () async {
    for (var i = 0; i < PcLinkServer.maxFailedAttempts; i++) {
      final response = await get(
        '$pcLinkApiPrefix/list',
        headers: {'authorization': 'Bearer 99999$i'},
      );
      expect(response.statusCode, HttpStatus.unauthorized);
    }
    final locked = await get(
      '$pcLinkApiPrefix/list',
      headers: {'authorization': 'Bearer $pin'},
    );
    expect(locked.statusCode, HttpStatus.tooManyRequests);

    now = now.add(PcLinkServer.lockout);
    final unlocked = await get(
      '$pcLinkApiPrefix/list',
      headers: {'authorization': 'Bearer $pin'},
    );
    expect(unlocked.statusCode, HttpStatus.ok);
  });

  test('registry opens PC tabs by host and port', () async {
    final registry = NetworkServiceRegistry.withServices([
      PcLinkService(available: true),
    ]);
    final result = await registry.connect(
      serviceName: 'PC',
      host: '127.0.0.1',
      username: 'pc-1',
      password: pin,
      port: port,
    );
    expect(result.connectedPath, '${root()}/');
    final service = registry.getServiceForPath('${root()}/Movies/sub');
    expect(service, isA<PcLinkService>());
    expect(await service!.listDirectory('${root()}/Movies/sub'), hasLength(1));
  });

  NetworkServiceRegistry restoringRegistry(String serverId) =>
      NetworkServiceRegistry.withServices(
        [PcLinkService(available: true)],
        savedLogins: (type) => [
          if (type == 'PC')
            NetworkCredentials(
              serviceType: 'PC',
              host: '127.0.0.1',
              username: serverId,
              password: pin,
              port: port,
            ),
        ],
      );

  test('a reopened PC tab reconnects from the saved PIN', () async {
    final registry = restoringRegistry('pc-1');
    final tab = '${root()}/Movies';
    expect(registry.getServiceForPath(tab), isNull);
    final result = await registry.restoreConnectionForPath(tab);
    expect(result?.success, isTrue, reason: result?.errorMessage);
    final service = registry.getServiceForPath(tab)!;
    expect(await service.listDirectory(tab), hasLength(2));
  });

  test('a saved PIN is not sent to a different PC', () async {
    final registry = restoringRegistry('another-pc');
    final result = await registry.restoreConnectionForPath('${root()}/');
    expect(result?.success, isFalse);
    expect(result?.errorMessage, PcLinkConnectFailure.otherPc.name);
    // No PIN was tried, so nothing counts towards the lockout.
    for (var i = 0; i < PcLinkServer.maxFailedAttempts - 1; i++) {
      await get('$pcLinkApiPrefix/list', headers: {'authorization': 'x'});
    }
    final ok = await get(
      '$pcLinkApiPrefix/list',
      headers: {'authorization': 'Bearer $pin'},
    );
    expect(ok.statusCode, HttpStatus.ok);
  });

  group('parseByteRange', () {
    test('cases', () {
      expect(parseByteRange(null, 100), isNull);
      expect(parseByteRange('bytes=0-9', 100), (0, 9));
      expect(parseByteRange('bytes=90-', 100), (90, 99));
      expect(parseByteRange('bytes=-10', 100), (90, 99));
      expect(parseByteRange('bytes=-500', 100), (0, 99));
      expect(parseByteRange('bytes=50-500', 100), (50, 99));
      expect(parseByteRange('bytes=100-', 100), (-1, -1));
      expect(parseByteRange('bytes=9-1', 100), (-1, -1));
      expect(parseByteRange('bytes=0-1,5-6', 100), isNull);
    });
  });

  test('share names are unique and path-safe', () {
    final shares = PcLinkShare.withUniqueNames([
      p.join('a', 'Movies'),
      p.join('b', 'movies'),
      p.join('c', 'Movies'),
    ]);
    expect(shares.map((s) => s.name), ['Movies', 'movies (2)', 'Movies (3)']);
  });

  group('adb', () {
    test('parses devices -l', () {
      final devices = parseAdbDevices(
        'List of devices attached\n'
        '2G0YC5ZF9P08C5         device product:eureka model:Quest_3 device:eureka transport_id:1\n'
        'emulator-5554 unauthorized transport_id:2\n'
        '\n',
      );
      expect(devices, [
        const AdbDevice(
          serial: '2G0YC5ZF9P08C5',
          state: 'device',
          model: 'Quest 3',
        ),
        const AdbDevice(serial: 'emulator-5554', state: 'unauthorized'),
      ]);
    });

    test('adds the reverse once and removes it on stop', () async {
      final calls = <String>[];
      var reversed = false;
      Future<ProcessResult> run(String exe, List<String> args) async {
        final line = args.join(' ');
        calls.add(line);
        var out = '';
        if (line == 'devices -l') {
          out =
              'List of devices attached\nQ1 device model:Quest_3\nQ2 unauthorized\n';
        } else if (line == '-s Q1 reverse --list') {
          out = reversed ? 'UsbFfs tcp:38765 tcp:5000\n' : '';
        } else if (line == '-s Q1 reverse tcp:38765 tcp:5000') {
          reversed = true;
        }
        return ProcessResult(0, 0, out, '');
      }

      final manager = AdbReverseManager(
        devicePort: pcLinkDevicePort,
        hostPort: 5000,
        runner: run,
        locate: () async => 'adb',
        pollInterval: const Duration(hours: 1),
      );
      await manager.start();
      expect(manager.status.value.linked, {'Q1'});
      expect(calls, contains('-s Q1 reverse tcp:38765 tcp:5000'));
      expect(calls.where((c) => c.contains('Q2 reverse')), isEmpty);

      calls.clear();
      await manager.poll();
      expect(calls, [
        'devices -l',
      ], reason: 'linked devices are not re-checked every poll');

      await manager.stop();
      expect(calls.last, '-s Q1 reverse --remove tcp:38765');
      manager.dispose();
    });

    test('reports a missing adb', () async {
      final manager = AdbReverseManager(
        devicePort: pcLinkDevicePort,
        hostPort: 5000,
        locate: () async => null,
      );
      await manager.start();
      expect(manager.status.value.searched, isTrue);
      expect(manager.status.value.adbPath, isNull);
      manager.dispose();
    });

    test('locates adb from ANDROID_HOME before PATH', () async {
      final exe = Platform.isWindows ? 'adb.exe' : 'adb';
      final sdk = p.join('sdk', 'platform-tools', exe);
      final found = await locateAdb(
        environment: {'ANDROID_HOME': 'sdk', 'PATH': 'bin'},
        exists: (path) async => path == sdk || path == p.join('bin', exe),
      );
      expect(found, sdk);
    });
  });

  test('discovery finds a responding PC and its Wi‑Fi port', () async {
    final responder = PcLinkDiscoveryResponder(
      info: () => const PcLinkInfo(id: 'pc-1', name: 'Desk'),
      serverPort: () => 4321,
      udpPort: 0,
    );
    await responder.start();
    addTearDown(responder.stop);
    final found = await discoverPcLinkHosts(
      timeout: const Duration(milliseconds: 600),
      udpPort: responder.port!,
      targets: [InternetAddress.loopbackIPv4],
    );
    expect(found, hasLength(1));
    expect(found.single.info.name, 'Desk');
    expect(found.single.port, 4321);
    expect(found.single.host, '127.0.0.1');
  });

  test('host shares over Wi‑Fi when asked, and stops with sharing', () async {
    final host = PcLinkHost(
      store: PcLinkSettingsStore(directory: () async => temp),
      useAdb: false,
      lanPort: 0,
      discoveryPort: 0,
    );
    await host.load();
    await host.addFolder(shared.path);
    await host.setEnabled(true);
    expect(host.lanPort, isNull);

    await host.setLan(true);
    final lanPort = host.lanPort!;
    final service = PcLinkService();
    final result = await service.connect(
      host: '127.0.0.1',
      username: host.settings!.serverId,
      password: host.settings!.pin,
      port: lanPort,
    );
    expect(result.success, isTrue, reason: result.errorMessage);
    await service.disconnect();

    await host.setEnabled(false);
    expect(host.lanPort, isNull);
    expect(host.isRunning, isFalse);
  });

  test('VR player accepts PC Link file URLs only', () {
    final pc = QuestVrSource.from(
      uri: 'http://192.168.1.5:38765$pcLinkApiPrefix/file/Movies/a.mp4?k=1',
    );
    expect(pc?.type, 'url');
    expect(
      QuestVrSource.from(uri: 'http://127.0.0.1:5555/stream?u=abc'),
      isNull,
      reason: 'the SMB proxy dies with the panel',
    );
  });

  test('host reports a failed settings load and retries it', () async {
    var fail = true;
    final host = PcLinkHost(
      store: PcLinkSettingsStore(
        directory: () async {
          if (fail) throw const FileSystemException('no app folder');
          return temp;
        },
      ),
    );
    await host.load();
    expect(host.settings, isNull);
    expect(host.error, contains('no app folder'));
    fail = false;
    await host.load();
    expect(host.settings, isNotNull);
  });

  group('settings', () {
    test('round-trip and repair', () async {
      final store = PcLinkSettingsStore(directory: () async => temp);
      final first = await store.load();
      expect(first.enabled, isFalse);
      expect(first.pin, matches(RegExp(r'^\d{6}$')));
      await store.save(first.copyWith(enabled: true, folders: ['C:/x']));
      final again = await store.load();
      expect(again.enabled, isTrue);
      expect(again.folders, ['C:/x']);
      expect(again.serverId, first.serverId);

      await File(
        p.join(temp.path, 'pc_link.json'),
      ).writeAsString(jsonEncode({'pin': 'abc', 'folders': 3}));
      final repaired = await store.load();
      expect(repaired.pin, matches(RegExp(r'^\d{6}$')));
      expect(repaired.folders, isEmpty);
    });
  });
}
