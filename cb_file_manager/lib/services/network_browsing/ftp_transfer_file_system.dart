import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../ssh/sftp_transfer.dart';
import 'ftp_client/index.dart';

/// An FTP session as one side of the transfer engine, so the network browser
/// can copy, move, delete, upload and download on it like on SFTP.
///
/// FTP has a single control connection and no ranged reads, so the engine
/// runs one stream. Downloads go through a temporary file instead of memory,
/// and uploads are spooled to one because the FTPS backend sends from a file.
class FtpTransferFileSystem implements TransferFileSystem {
  FtpTransferFileSystem(this._client);
  final FtpServiceAdapter _client;

  @override
  p.Context get paths => p.posix;

  static String _absolute(String path) {
    final normalized = p.posix.normalize(path);
    return normalized.startsWith('/') ? normalized : '/$normalized';
  }

  @override
  Future<String> home() async => '/';

  @override
  String? parent(String path) {
    final absolute = _absolute(path);
    return absolute == '/' ? null : p.posix.dirname(absolute);
  }

  @override
  Future<List<TransferEntry>> list(String directory) async {
    final dir = _absolute(directory);
    return [
      for (final info in await _client.listEntries(dir))
        if (info.name.isNotEmpty && info.name != '.' && info.name != '..')
          TransferEntry(
            name: info.name,
            path: p.posix.join(dir, info.name),
            isDirectory: info.isDirectory,
            // A link is never followed, so deleting one cannot empty the
            // folder it points to.
            isLink: info.permissions?.startsWith('l') ?? false,
            size: info.isDirectory ? 0 : info.size,
            modified: info.lastModified,
          ),
    ];
  }

  /// FTP has no stat command, so the parent listing is searched instead. A
  /// missing parent means nothing exists there; any other listing failure is
  /// rethrown, so a broken data channel cannot pass for "free to overwrite".
  @override
  Future<bool?> kind(String path) async {
    final target = _absolute(path);
    if (target == '/') return true;
    final parentDir = p.posix.dirname(target);
    final List<TransferEntry> siblings;
    try {
      siblings = await list(parentDir);
    } catch (_) {
      if (await kind(parentDir) != true) return null;
      rethrow;
    }
    final name = p.posix.basename(target);
    for (final entry in siblings) {
      if (entry.name == name) return entry.isDirectory;
    }
    return null;
  }

  static void _check(bool ok, String operation, String path) {
    if (!ok) throw FileSystemException('FTP $operation failed', path);
  }

  @override
  Future<void> createDirectory(String path) async {
    final target = _absolute(path);
    _check(await _client.createDirectory(target), 'MKD', target);
  }

  @override
  Stream<Uint8List> read(String path, {int offset = 0, int? length}) async* {
    final temp = await Directory.systemTemp.createTemp('cb-ftp-');
    try {
      final file = File(p.join(temp.path, 'data'));
      await _client.downloadToFile(_absolute(path), file.path);
      await for (final chunk in file.openRead(
        offset,
        length == null ? null : offset + length,
      )) {
        yield chunk is Uint8List ? chunk : Uint8List.fromList(chunk);
      }
    } finally {
      try {
        await temp.delete(recursive: true);
      } catch (_) {}
    }
  }

  @override
  int get streams => 1;

  @override
  void releaseStreams() {}

  @override
  Future<void> write(
    String path,
    Stream<Uint8List> data,
    void Function(int written) onProgress,
  ) async {
    final target = _absolute(path);
    final temp = await Directory.systemTemp.createTemp('cb-ftp-');
    try {
      final file = File(p.join(temp.path, 'data'));
      final sink = file.openWrite();
      try {
        await sink.addStream(data);
      } finally {
        await sink.close();
      }
      _check(
        await _client.uploadFileWithProgress(file.path, target, onProgress),
        'STOR',
        target,
      );
    } finally {
      try {
        await temp.delete(recursive: true);
      } catch (_) {}
    }
  }

  @override
  Future<void> deleteFile(String path) async {
    final target = _absolute(path);
    _check(await _client.deleteFile(target), 'DELE', target);
  }

  @override
  Future<void> deleteDirectory(String path) async {
    final target = _absolute(path);
    _check(await _client.deleteDirectory(target), 'RMD', target);
  }

  @override
  Future<void> rename(String from, String to) async {
    final source = _absolute(from);
    _check(await _client.rename(source, _absolute(to)), 'RENAME', source);
  }
}
