import 'package:cb_file_manager/bloc/network_browsing/network_browsing_bloc.dart';
import 'package:cb_file_manager/bloc/network_browsing/network_browsing_event.dart';
import 'package:cb_file_manager/bloc/network_browsing/network_browsing_state.dart';
import 'package:cb_file_manager/models/database/network_credentials.dart';
import 'package:cb_file_manager/services/network_browsing/ftp_service.dart';
import 'package:cb_file_manager/services/network_browsing/network_service_registry.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_ftp_server.dart';

/// A tab reopened after a restart points at an FTP server the fresh registry
/// has no connection to; Try again must log in from the saved login.
void main() {
  late FakeFtpServer server;
  late String tabPath;
  late List<NetworkCredentials> saved;
  late NetworkServiceRegistry registry;
  final blocs = <NetworkBrowsingBloc>[];

  setUp(() async {
    server = await FakeFtpServer.start();
    tabPath =
        '#network/FTP/${Uri.encodeComponent('user@127.0.0.1:${server.port}')}/';
    saved = [
      NetworkCredentials(
        serviceType: 'FTP',
        host: '127.0.0.1',
        username: 'user',
        password: 'secret',
        port: server.port,
        additionalOptions: '{"ftpSecurity":"none"}',
      ),
    ];
    registry = NetworkServiceRegistry.withServices([
      FTPService(),
    ], savedLogins: (type) => type == 'FTP' ? saved : const []);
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

  NetworkBrowsingBloc browser() =>
      NetworkBrowsingBloc(registry: registry)..also(blocs.add);

  Future<NetworkBrowsingState> settle(NetworkBrowsingBloc bloc) =>
      bloc.stream.firstWhere(
        (s) => !s.isLoading && !s.isLoadingMore && (s.hasError || s.hasFiles),
      );

  test('a reopened tab logs in from its saved login and lists', () async {
    final bloc = browser();
    final done = settle(bloc);
    bloc.add(NetworkDirectoryRequested(tabPath));
    final state = await done;

    expect(state.errorMessage, isNull);
    expect(state.files!.map((f) => f.path.split('/').last), ['hello.txt']);
    expect(server.logins, 1);
    expect(registry.activeConnections, hasLength(1));
  });

  test('concurrent restores finish promptly with one login', () async {
    final first = registry.restoreConnectionForPath(tabPath);
    final second = registry.restoreConnectionForPath(tabPath);
    expect(identical(first, second), isTrue);
    // Well under the listing timeout, which would otherwise hide a hang.
    final result = await first.timeout(const Duration(seconds: 2));
    expect(result!.success, isTrue);
    expect(server.logins, 1);
  });

  test('two reopened tabs on one server share a single login', () async {
    final first = browser();
    final second = browser();
    final firstDone = settle(first);
    final secondDone = settle(second);
    first.add(NetworkDirectoryRequested(tabPath));
    second.add(NetworkDirectoryRequested(tabPath));

    expect((await firstDone).hasFiles, isTrue);
    expect((await secondDone).hasFiles, isTrue);
    expect(server.logins, 1);
    expect(registry.activeConnections, hasLength(1));
  });

  test(
    'without a saved login the tab reports the missing connection',
    () async {
      saved = [];
      final bloc = browser();
      final done = settle(bloc);
      bloc.add(NetworkDirectoryRequested(tabPath));

      expect((await done).errorMessage, contains('No connected service'));
      expect(server.logins, 0);
    },
  );

  test('a saved login for another user is not used', () async {
    saved.first.username = 'someone-else';
    final bloc = browser();
    final done = settle(bloc);
    bloc.add(NetworkDirectoryRequested(tabPath));

    expect((await done).hasError, isTrue);
    expect(server.logins, 0);
  });
}

extension<T> on T {
  T also(void Function(T) action) {
    action(this);
    return this;
  }
}
