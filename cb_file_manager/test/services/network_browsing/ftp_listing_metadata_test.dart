import 'dart:io';

import 'package:cb_file_manager/services/network_browsing/ftp_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_ftp_server.dart';

void main() {
  test(
    'listing records size and date, and getFileSize reuses them without listing again',
    () async {
      final server = await FakeFtpServer.start();
      final service = FTPService();
      addTearDown(server.close);
      addTearDown(service.disconnect);
      final result = await service.connect(
        host: '127.0.0.1',
        username: 'user',
        password: 'secret',
        port: server.port,
      );
      expect(result.success, isTrue, reason: result.errorMessage);
      final root =
          '#network/FTP/${Uri.encodeComponent(Uri.parse(service.basePath).authority)}';

      final items = await service.listDirectory('$root/');
      expect(items.map((e) => e.path), ['$root/hello.txt']);
      expect(items.single, isA<File>());
      final meta = service.getMeta('$root/hello.txt');
      expect(meta?.size, 5);
      expect(meta?.isDirectory, isFalse);
      expect(meta?.modified, isNotNull);

      final listingsBefore = server.listings;
      expect(await service.getFileSize('$root/hello.txt'), 5);
      expect(await service.getFileSize('/hello.txt'), 5);
      expect(server.listings, listingsBefore);
    },
  );
}
