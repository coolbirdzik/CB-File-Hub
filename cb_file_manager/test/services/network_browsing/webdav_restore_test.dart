import 'dart:io';

import 'package:cb_file_manager/bloc/network_browsing/network_browsing_bloc.dart';
import 'package:cb_file_manager/bloc/network_browsing/network_browsing_event.dart';
import 'package:cb_file_manager/bloc/network_browsing/network_browsing_state.dart';
import 'package:cb_file_manager/models/database/network_credentials.dart';
import 'package:cb_file_manager/services/network_browsing/network_service_registry.dart';
import 'package:cb_file_manager/services/network_browsing/webdav_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// Answers PROPFIND with one file, `hello.txt`, and counts connection tests.
class _FakeWebDavServer {
  _FakeWebDavServer._(this._server) {
    _server.listen((request) async {
      await request.drain<void>();
      if (request.method != 'PROPFIND') {
        request.response.statusCode = HttpStatus.methodNotAllowed;
      } else {
        // The service tests a connection with a Depth: 0 PROPFIND.
        if (request.headers.value('Depth') == '0') logins++;
        request.response.statusCode = 207;
        request.response.write(
          '<?xml version="1.0"?><D:multistatus xmlns:D="DAV:">'
          '<D:response><D:href>/</D:href><D:propstat><D:prop>'
          '<D:resourcetype><D:collection/></D:resourcetype>'
          '</D:prop></D:propstat></D:response>'
          '<D:response><D:href>/hello.txt</D:href><D:propstat><D:prop>'
          '<D:getcontentlength>5</D:getcontentlength>'
          '</D:prop></D:propstat></D:response></D:multistatus>',
        );
      }
      await request.response.close();
    });
  }

  static Future<_FakeWebDavServer> start() async => _FakeWebDavServer._(
    await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
  );

  final HttpServer _server;
  int logins = 0;
  int get port => _server.port;
  Future<void> close() => _server.close(force: true);
}

void main() {
  late _FakeWebDavServer server;
  late List<NetworkCredentials> saved;
  late NetworkServiceRegistry registry;
  const tabPath = '#network/WEBDAV/127.0.0.1/';
  final blocs = <NetworkBrowsingBloc>[];

  setUp(() async {
    server = await _FakeWebDavServer.start();
    saved = [
      NetworkCredentials(
        serviceType: 'WebDAV',
        host: '127.0.0.1',
        username: 'user',
        password: 'secret',
        port: server.port,
        additionalOptions: '{"useSSL":false}',
      ),
    ];
    registry = NetworkServiceRegistry.withServices([
      WebDAVService(),
    ], savedLogins: (type) => type == 'WebDAV' ? saved : const []);
  });

  tearDown(() async {
    for (final bloc in blocs) {
      await bloc.close();
    }
    blocs.clear();
    for (final service in registry.activeConnections.values) {
      await service.disconnect();
    }
    await server.close();
  });

  Future<NetworkBrowsingState> request(String path) {
    final bloc = NetworkBrowsingBloc(registry: registry);
    blocs.add(bloc);
    final done = bloc.stream.firstWhere(
      (s) => !s.isLoading && !s.isLoadingMore && (s.hasError || s.hasFiles),
    );
    bloc.add(NetworkDirectoryRequested(path));
    return done;
  }

  test(
    'a reopened WebDAV tab logs in from its saved login and lists',
    () async {
      final state = await request(tabPath);

      expect(state.errorMessage, isNull);
      // Listed files stand in as local temp paths ending in the remote name.
      expect(state.files, hasLength(1));
      expect(state.files!.single.path, endsWith('hello.txt'));
      expect(server.logins, 1);
    },
  );

  test('two reopened WebDAV tabs on one server share one login', () async {
    final results = await Future.wait([request(tabPath), request(tabPath)]);

    expect(results.every((s) => s.hasFiles), isTrue);
    expect(server.logins, 1);
    expect(registry.activeConnections, hasLength(1));
  });

  test('without a saved login the WebDAV tab reports it', () async {
    saved = [];
    final state = await request(tabPath);

    expect(state.errorMessage, contains('No connected service'));
    expect(server.logins, 0);
  });

  test('a second WebDAV server does not take over the first one', () async {
    final other = await _FakeWebDavServer.start();
    addTearDown(other.close);
    for (final port in [server.port, other.port]) {
      final result = await registry.connect(
        serviceName: 'WebDAV',
        host: '127.0.0.1',
        username: 'user',
        password: 'secret',
        port: port,
        additionalOptions: {'useSSL': false},
      );
      expect(result.success, isTrue, reason: result.errorMessage);
    }

    final services = registry.activeConnections.values.toList();
    expect(services, hasLength(2));
    expect(identical(services.first, services.last), isFalse);
    expect(services.first.basePath, endsWith(':${server.port}'));
    expect(services.last.basePath, endsWith(':${other.port}'));
  });
}
