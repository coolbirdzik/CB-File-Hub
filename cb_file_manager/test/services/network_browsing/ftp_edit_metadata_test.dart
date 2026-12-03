import 'package:cb_file_manager/services/network_browsing/ftp_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_ftp_server.dart';
import '../ssh/memory_transfer_file_system.dart';

void main() {
  test(
    'edit commit updates only its FTP metadata and notifies its exact path',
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
      final source = service.transferFileSystem;
      final prefix =
          '#network/FTP/${Uri.encodeComponent(Uri.parse(service.basePath).authority)}';
      final when = DateTime(2026, 12, 2, 12);
      service.recordUploadedEdit(
        source: source,
        remotePath: '/other.txt',
        size: 7,
        syncedAt: when,
      );
      final other = service.getMeta('$prefix/other.txt');
      expect(other?.size, 7);
      final changed = service.editedFileChanges.first;
      service.recordUploadedEdit(
        source: MemoryTransferFileSystem(),
        remotePath: '/other.txt',
        size: 99,
        syncedAt: when,
      );
      service.recordUploadedEdit(
        source: source,
        remotePath: '/hello.txt',
        size: 123,
        syncedAt: when,
      );
      expect(await changed, '$prefix/hello.txt');
      expect(service.getMeta('$prefix/hello.txt')?.size, 123);
      expect(service.getMeta('$prefix/hello.txt')?.modified, when);
      expect(service.getMeta('$prefix/other.txt'), same(other));
    },
  );
}
