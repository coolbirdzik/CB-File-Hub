import 'package:cb_file_manager/services/network_browsing/ftp_client/ftp_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FtpClient.loginCredentials', () {
    test('blank username and password log in anonymously', () {
      expect(FtpClient.loginCredentials('', ''), (
        username: 'anonymous',
        password: 'anonymous@',
      ));
      expect(FtpClient.loginCredentials('  ', null), (
        username: 'anonymous',
        password: 'anonymous@',
      ));
      expect(FtpClient.loginCredentials(null, null), (
        username: 'anonymous',
        password: 'anonymous@',
      ));
    });

    test('anonymous user without password gets the conventional one', () {
      expect(FtpClient.loginCredentials('Anonymous', ''), (
        username: 'Anonymous',
        password: 'anonymous@',
      ));
    });

    test('blank username keeps a typed password', () {
      expect(FtpClient.loginCredentials('', 'me@example.com'), (
        username: 'anonymous',
        password: 'me@example.com',
      ));
    });

    test('named users are passed through unchanged', () {
      expect(FtpClient.loginCredentials(' alice ', 'secret'), (
        username: 'alice',
        password: 'secret',
      ));
      expect(FtpClient.loginCredentials('alice', ''), (
        username: 'alice',
        password: '',
      ));
    });
  });
}
