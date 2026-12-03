import 'dart:io';
import 'dart:typed_data';

import 'package:cb_file_manager/services/network_browsing/remote_edit_session.dart';
import 'package:flutter_test/flutter_test.dart';

import '../ssh/memory_transfer_file_system.dart';

class _FtpFixture extends MemoryTransferFileSystem {
  bool failRename = false;
  void Function()? afterStage;
  int replacements = 0;
  final deleted = <String>[];

  @override
  Future<void> write(
    String path,
    Stream<Uint8List> data,
    void Function(int written) onProgress,
  ) async {
    await super.write(path, data, onProgress);
    afterStage?.call();
  }

  @override
  Future<void> rename(String from, String to) async {
    if (failRename) throw StateError('Server refuses overwrite by rename');
    files[to] = files.remove(from)!;
    replacements++;
  }

  @override
  Future<void> deleteFile(String path) async {
    deleted.add(path);
    await super.deleteFile(path);
  }
}

void main() {
  const path = '/config.txt';
  late _FtpFixture fs;
  late RemoteEditSession session;
  setUp(() async {
    fs = _FtpFixture()..addFile(path, 'original');
    session = RemoteEditSession(fs: fs, remotePath: path);
    await session.start();
  });
  tearDown(() async {
    final parent = session.localFile?.parent;
    session.dispose();
    if (parent != null) {
      expect(parent.parent.absolute.path, Directory.systemTemp.absolute.path);
      expect(
        parent.path.split(Platform.pathSeparator).last,
        startsWith('cb-remote-edit-'),
      );
      await parent.delete(recursive: true);
    }
  });

  Future<void> edit(String content) async {
    await session.localFile!.writeAsString(content, flush: true);
    // Avoid relying on the host filesystem's timestamp resolution.
    await session.localFile!.setLastModified(
      DateTime.now().add(Duration(seconds: content.length + 1)),
    );
  }

  test(
    'downloads then uploads only a stable edit, retaining the copy',
    () async {
      expect(await session.localFile!.readAsString(), 'original');
      expect(session.status, RemoteEditStatus.watching);
      await session.poll();
      expect(fs.replacements, 0);
      await edit('first');
      await session.poll();
      expect(session.status, RemoteEditStatus.pending);
      expect(fs.text(path), 'original');
      await edit('second');
      await session.poll();
      expect(fs.replacements, 0);
      await session.poll();
      expect(session.status, RemoteEditStatus.awaitingConfirmation);
      expect(fs.replacements, 0);
      expect(fs.text(path), 'original');
      await session.confirmPending();
      expect(session.status, RemoteEditStatus.synced);
      expect(fs.text(path), 'second');
      expect(session.lastSynced?.size, 'second'.length);
      expect(fs.files.keys, [path]);
      await session.poll();
      expect(fs.replacements, 1);
      expect(await session.localFile!.readAsString(), 'second');
    },
  );

  test(
    'detects same-size remote conflict and pauses without overwriting',
    () async {
      fs.addFile(path, 'external');
      await edit('my edits');
      await session.poll();
      await session.poll();
      await session.confirmPending();
      expect(session.status, RemoteEditStatus.conflict);
      expect(fs.text(path), 'external');
      expect(fs.replacements, 0);
      expect(await session.localFile!.readAsString(), 'my edits');
      await session.poll(retry: true);
      expect(session.status, RemoteEditStatus.conflict);
      fs.addFile(path, 'original');
      await session.poll(retry: true);
      expect(session.status, RemoteEditStatus.synced);
      expect(fs.text(path), 'my edits');
    },
  );

  test(
    'checks for conflicts again after staging and cleans only the stage',
    () async {
      fs.afterStage = () => fs.addFile(path, 'server changed');
      await edit('local edit');
      await session.poll();
      await session.poll();
      await session.confirmPending();
      expect(session.status, RemoteEditStatus.conflict);
      expect(fs.text(path), 'server changed');
      expect(fs.files.keys, [path]);
      expect(fs.deleted.single, startsWith('/cb-edit-'));
    },
  );

  test('failed replace preserves original and the working copy', () async {
    fs.failRename = true;
    await edit('local edit');
    await session.poll();
    await session.poll();
    await session.confirmPending();
    expect(session.status, RemoteEditStatus.failed);
    expect(fs.text(path), 'original');
    expect(await session.localFile!.readAsString(), 'local edit');
    expect(fs.deleted.single, startsWith('/cb-edit-'));
    expect(fs.files.keys, [path]);
    fs.failRename = false;
    await session.poll(retry: true);
    expect(fs.text(path), 'local edit');
    expect(session.status, RemoteEditStatus.synced);
  });

  test('remote deletion does not recreate a file automatically', () async {
    fs.files.remove(path);
    await edit('local edit');
    await session.poll();
    await session.poll();
    await session.confirmPending();
    expect(session.status, RemoteEditStatus.conflict);
    expect(fs.files, isEmpty);
    expect(await session.localFile!.readAsString(), 'local edit');
  });

  test('empty file save is valid', () async {
    await edit('');
    await session.poll();
    await session.poll();
    await session.confirmPending();
    expect(session.status, RemoteEditStatus.synced);
    expect(fs.text(path), '');
  });

  test('detects an editor replacing the local working file', () async {
    await session.poll();
    final local = session.localFile!;
    final replacement = File('${local.path}.new');
    await replacement.writeAsString('atomic save', flush: true);
    // On Windows the destination must be removed before a rename.
    await local.delete();
    await session.poll();
    expect(fs.text(path), 'original');
    await replacement.rename(local.path);
    await session.poll();
    await session.poll();
    await session.confirmPending();
    expect(session.status, RemoteEditStatus.synced);
    expect(fs.text(path), 'atomic save');
  });

  test(
    'skipping a version does not upload or prompt again until a new edit',
    () async {
      await edit('first edit');
      await session.poll();
      await session.poll();
      expect(session.awaitingConfirmation, isTrue);
      session.skipPending();
      expect(session.status, RemoteEditStatus.skipped);
      await session.poll();
      await session.poll();
      expect(session.status, RemoteEditStatus.skipped);
      expect(fs.replacements, 0);
      expect(fs.text(path), 'original');
      expect(await session.localFile!.readAsString(), 'first edit');
      await edit('another edit');
      await session.poll();
      await session.poll();
      expect(session.awaitingConfirmation, isTrue);
      await session.confirmPending();
      expect(fs.text(path), 'another edit');
    },
  );

  test(
    'a save while the confirmation is open requires fresh approval',
    () async {
      await edit('first edit');
      await session.poll();
      await session.poll();
      expect(session.awaitingConfirmation, isTrue);
      await edit('newer version');
      await session.confirmPending();
      expect(fs.replacements, 0);
      expect(session.status, RemoteEditStatus.pending);
      await session.poll();
      expect(session.awaitingConfirmation, isTrue);
      await session.confirmPending();
      expect(fs.text(path), 'newer version');
    },
  );

  test('remote filename is not used as a shell command', () async {
    const specialPath = '/file&name%!.txt';
    fs.addFile(specialPath, 'text');
    final special = RemoteEditSession(fs: fs, remotePath: specialPath);
    await special.start();
    final local = special.localFile!;
    try {
      expect(
        local.path.split(Platform.pathSeparator).last,
        'edit-file_name__.txt',
      );
      expect(await local.readAsString(), 'text');
    } finally {
      special.dispose();
      expect(
        local.parent.parent.absolute.path,
        Directory.systemTemp.absolute.path,
      );
      expect(
        local.parent.path.split(Platform.pathSeparator).last,
        startsWith('cb-remote-edit-'),
      );
      await local.parent.delete(recursive: true);
    }
  });

  test('refuses a remote file larger than the editing limit', () async {
    final limited = RemoteEditSession(fs: fs, remotePath: path, maxBytes: 2);
    addTearDown(limited.dispose);
    await limited.start();
    expect(limited.status, RemoteEditStatus.failed);
    expect(limited.localFile, isNull);
    expect(fs.replacements, 0);
  });
}
