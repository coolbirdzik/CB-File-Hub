import 'dart:convert';
import 'dart:io';

/// Just enough of an FTP server to log in, list `/` and drop the session.
class FakeFtpServer {
  FakeFtpServer._(this._server) {
    _server.listen(_serve);
  }

  static Future<FakeFtpServer> start() async =>
      FakeFtpServer._(await ServerSocket.bind(InternetAddress.loopbackIPv4, 0));

  final ServerSocket _server;
  final List<Socket> _controls = [];
  int logins = 0;
  int listings = 0;

  /// Closes the control connection when the next listing starts.
  bool dropOnNextListing = false;

  int get port => _server.port;

  /// Simulates the server or a NAT timing out the idle control connection.
  Future<void> dropSessions() async {
    for (final socket in _controls) {
      socket.destroy();
    }
    _controls.clear();
    // Let the client observe the close before the next request.
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }

  Future<void> close() async {
    await dropSessions();
    await _server.close();
  }

  void _serve(Socket socket) {
    _controls.add(socket);
    ServerSocket? passive;
    void reply(String line) => socket.write('$line\r\n');
    reply('220 ready');
    socket
        .cast<List<int>>()
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(
          (line) async {
            final command = line.split(' ').first.toUpperCase();
            final argument = line.length > command.length
                ? line.substring(command.length + 1)
                : '';
            switch (command) {
              case 'USER':
                reply('331 password please');
              case 'PASS':
                logins++;
                reply('230 logged in');
              case 'TYPE' || 'NOOP':
                reply('200 ok');
              case 'PWD':
                reply('257 "/" is current directory');
              case 'CWD':
                reply(
                  argument == '/' ? '250 ok' : '550 No such file or directory',
                );
              case 'PASV' when dropOnNextListing:
                dropOnNextListing = false;
                socket.destroy();
              case 'PASV':
                passive = await ServerSocket.bind(
                  InternetAddress.loopbackIPv4,
                  0,
                );
                final p = passive!.port;
                reply(
                  '227 Entering Passive Mode (127,0,0,1,${p ~/ 256},${p % 256})',
                );
              case 'LIST':
                listings++;
                final data = await passive!.first;
                reply('150 listing');
                data.write(
                  '-rw-r--r-- 1 owner group 5 Jan 01 00:00 hello.txt\r\n',
                );
                await data.close();
                await passive!.close();
                reply('226 done');
              default:
                reply('502 not implemented');
            }
          },
          onError: (_) {},
          cancelOnError: true,
        );
  }
}
