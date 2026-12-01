import 'package:cb_file_manager/services/network_browsing/ftp_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_ftp_server.dart';

void main() {
  late FakeFtpServer server;
  late FTPService service;
  late String root;

  setUp(() async {
    server = await FakeFtpServer.start();
    service = FTPService();
    final result = await service.connect(
      host: '127.0.0.1',
      username: 'user',
      password: 'secret',
      port: server.port,
    );
    expect(result.success, isTrue, reason: result.errorMessage);
    root = '#network/FTP/127.0.0.1:${server.port}/';
  });

  tearDown(() async {
    await service.disconnect();
    await server.close();
  });

  Future<List<String>> names(String path) async => [
    for (final entity in await service.listDirectory(path))
      entity.path.split('/').last,
  ];

  test('listing after the server dropped the session logs in again', () async {
    expect(await names(root), contains('hello.txt'));
    expect(server.logins, 1);

    await server.dropSessions();

    expect(await names(root), contains('hello.txt'));
    expect(server.logins, 2);
    expect(service.isConnected, isTrue);
  });

  test('a session dropped mid-listing logs in again and retries', () async {
    server.dropOnNextListing = true;

    expect(await names(root), contains('hello.txt'));
    expect(server.logins, 2);
  });

  test('a server error reply keeps the session and does not log in again', () {
    return expectLater(
      service.listDirectory('${root}missing'),
      throwsA(anything),
    ).then((_) => expect(server.logins, 1));
  });

  test('a disconnected service never logs in again by itself', () async {
    await service.disconnect();
    await expectLater(service.listDirectory(root), throwsA(anything));
    expect(server.logins, 1);
  });
}
