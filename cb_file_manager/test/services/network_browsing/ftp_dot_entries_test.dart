import 'package:cb_file_manager/services/network_browsing/ftp_client/ftp_file_info.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseDirectoryListing drops . and ..', () {
    test('Unix LIST -a listing', () {
      const listing =
          'drwxr-xr-x 2 user group 4096 Jan 1 2022 .\n'
          'drwxr-xr-x 9 user group 4096 Jan 1 2022 ..\n'
          'drwxr-xr-x 2 user group 4096 Jan 1 2022 photos\n'
          '-rw-r--r-- 1 user group 12 Jan 1 2022 a . b.txt\n'
          '-rw-r--r-- 1 user group 12 Jan 1 2022 .hidden\n';
      final items = FtpFileInfo.parseDirectoryListing(listing, '/home');
      expect(items.map((e) => e.name), ['photos', 'a . b.txt', '.hidden']);
      expect(items.first.path, '/home/photos');
    });

    test('Windows / IIS listing', () {
      const listing =
          '01-01-22  12:00PM       <DIR>          .\n'
          '01-01-22  12:00PM       <DIR>          ..\n'
          '01-01-22  12:00PM       <DIR>          photos\n'
          '01-01-22  12:00PM                 1234 file.txt\n';
      final items = FtpFileInfo.parseDirectoryListing(listing, '/');
      expect(items.map((e) => e.name), ['photos', 'file.txt']);
    });

    test('name-only listing', () {
      final items = FtpFileInfo.parseDirectoryListing('.\n..\nphotos\n', '/');
      expect(items.map((e) => e.name), ['photos']);
    });
  });
}
