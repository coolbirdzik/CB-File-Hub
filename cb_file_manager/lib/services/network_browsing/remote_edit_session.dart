import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../ssh/sftp_transfer.dart';

enum RemoteEditStatus {
  downloading,
  watching,
  pending,
  awaitingConfirmation,
  skipped,
  uploading,
  synced,
  conflict,
  failed,
}

/// One explicitly opened remote edit. The working copy is intentionally kept
/// after closing so an editor or a failed upload never loses the user's work.
///
/// FTP cannot conditionally replace a file. Compare its bytes with the last
/// downloaded/synced version, stage new bytes separately, check again and
/// request a rename over the destination. Never delete the destination to
/// accommodate servers that reject overwrite-by-rename.
class RemoteEditSession extends ChangeNotifier {
  static const maxEditableBytes = 32 * 1024 * 1024;

  RemoteEditSession({
    required this.fs,
    required this.remotePath,
    this.maxBytes = maxEditableBytes,
  });

  final TransferFileSystem fs;
  final String remotePath;
  final int maxBytes;
  RemoteEditStatus status = RemoteEditStatus.downloading;
  File? localFile;
  Object? error;
  double progress = 0;
  ({int size, DateTime syncedAt})? lastSynced;
  Digest? _baseline;
  Digest? _candidate;
  Digest? _ignoredDigest;
  (int, DateTime, DateTime)? _observedStamp;
  bool _working = false;
  bool _disposed = false;

  bool get busy => _working;
  bool get awaitingConfirmation =>
      status == RemoteEditStatus.awaitingConfirmation;
  bool get paused =>
      status == RemoteEditStatus.conflict || status == RemoteEditStatus.failed;

  void _status(RemoteEditStatus value, [Object? reason]) {
    status = value;
    error = reason;
    if (!_disposed) notifyListeners();
  }

  Future<Uint8List> _boundedBytes(Stream<List<int>> stream) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in stream) {
      if (builder.length + chunk.length > maxBytes) {
        throw FileSystemException('Remote edit exceeds $maxBytes bytes');
      }
      builder.add(chunk);
    }
    return builder.takeBytes();
  }

  Future<Uint8List> _readRemote() async {
    final entries = await fs.list(fs.paths.dirname(remotePath));
    final entry = entries.where((e) => e.path == remotePath).firstOrNull;
    if (entry == null || entry.isDirectory || entry.isLink) {
      throw const _RemoteEditConflict();
    }
    if (entry.size > maxBytes) {
      throw FileSystemException('Remote edit exceeds $maxBytes bytes');
    }
    return _boundedBytes(fs.read(remotePath));
  }

  Future<void> start() async {
    if (_working || _disposed || localFile != null) return;
    _working = true;
    _status(RemoteEditStatus.downloading);
    try {
      final original = await _readRemote();
      if (_disposed) return;
      final directory = await Directory.systemTemp.createTemp(
        'cb-remote-edit-',
      );
      // Remote names are untrusted. Restrict the local name to shell-neutral
      // characters as external application launchers may use shell handlers.
      // A fixed prefix also avoids Windows reserved device names.
      final name = fs.paths
          .basename(remotePath)
          .replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_')
          .replaceAll(RegExp(r'[. ]+$'), '');
      final extension = p.extension(name);
      final localName = name.length > 100
          ? 'file${extension.length <= 16 ? extension : ''}'
          : name;
      final file = File(p.join(directory.path, 'edit-$localName'));
      await file.writeAsBytes(original, flush: true);
      localFile = file;
      _baseline = sha256.convert(original);
      _status(RemoteEditStatus.watching);
    } on _RemoteEditConflict {
      _status(RemoteEditStatus.conflict);
    } catch (e) {
      _status(RemoteEditStatus.failed, e);
    } finally {
      _working = false;
      if (!_disposed) notifyListeners();
    }
  }

  /// Polling catches editors that replace the file by rename, not just writes
  /// to the original inode. Two equal snapshots debounce incomplete saves.
  /// An automatic poll only requests confirmation. An explicit Upload or
  /// Retry still verifies the server baseline and never forces overwrite.
  Future<void> poll({bool retry = false}) => _poll(retry: retry);

  /// Approve only the stable version shown in the confirmation dialog. If
  /// another save happened meanwhile, it must settle and be confirmed again.
  Future<void> confirmPending() async {
    final approved = _candidate;
    if (!awaitingConfirmation || approved == null || busy) return;
    await _poll(retry: true, approved: approved);
  }

  void skipPending() {
    if (!awaitingConfirmation || busy || _disposed) return;
    _ignoredDigest = _candidate;
    _candidate = null;
    _status(RemoteEditStatus.skipped);
  }

  Future<void> _poll({required bool retry, Digest? approved}) async {
    final file = localFile;
    if (_disposed ||
        _working ||
        file == null ||
        ((paused || awaitingConfirmation) && !retry)) {
      return;
    }
    _working = true;
    try {
      final type = await FileSystemEntity.type(file.path, followLinks: false);
      if (type == FileSystemEntityType.notFound) {
        _candidate = null;
        _observedStamp = null;
        if (awaitingConfirmation || status == RemoteEditStatus.pending) {
          _status(RemoteEditStatus.watching);
        }
        return;
      }
      if (type != FileSystemEntityType.file) {
        throw FileSystemException('Local working copy is not a regular file');
      }
      final stat = await file.stat();
      final stamp = (stat.size, stat.modified, stat.changed);
      if (!retry && _candidate == null && stamp == _observedStamp) return;
      final snapshot = await _boundedBytes(file.openRead());
      _observedStamp = stamp;
      final digest = sha256.convert(snapshot);
      if (digest == _baseline) {
        _candidate = null;
        _ignoredDigest = null;
        if (status == RemoteEditStatus.conflict &&
            sha256.convert(await _readRemote()) != _baseline) {
          return;
        }
        if (status == RemoteEditStatus.pending ||
            awaitingConfirmation ||
            status == RemoteEditStatus.skipped ||
            paused) {
          _status(RemoteEditStatus.watching);
        }
        return;
      }
      if (!retry && digest == _ignoredDigest) return;
      _ignoredDigest = null;
      if (approved != null && digest != approved) {
        _candidate = digest;
        _status(RemoteEditStatus.pending);
        return;
      }
      if (digest != _candidate && !retry) {
        _candidate = digest;
        _status(RemoteEditStatus.pending);
        return;
      }
      if (!retry) {
        _status(RemoteEditStatus.awaitingConfirmation);
        return;
      }
      _candidate = digest;
      progress = 0;
      _status(RemoteEditStatus.uploading);
      await _upload(snapshot, digest);
      _baseline = digest;
      _candidate = null;
      lastSynced = (size: snapshot.length, syncedAt: DateTime.now());
      _status(RemoteEditStatus.synced);
    } on _RemoteEditConflict {
      _status(RemoteEditStatus.conflict);
    } catch (e) {
      _status(RemoteEditStatus.failed, e);
    } finally {
      _working = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> _upload(Uint8List snapshot, Digest digest) async {
    final current = sha256.convert(await _readRemote());
    // Handles a previous successful rename whose reply was lost.
    if (current == digest) return;
    if (current != _baseline) throw const _RemoteEditConflict();
    if (_disposed) return;
    final random = Random.secure();
    final nonce = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final staged = fs.paths.join(
      fs.paths.dirname(remotePath),
      'cb-edit-$nonce.tmp',
    );
    if (await fs.kind(staged) != null) {
      throw StateError('Remote edit staging name already exists');
    }
    var renamed = false;
    try {
      await fs.write(staged, Stream.value(snapshot), (written) {
        final value = snapshot.isEmpty
            ? 1.0
            : (written / snapshot.length).clamp(0.0, 1.0);
        if ((value * 100).floor() != (progress * 100).floor()) {
          progress = value;
          if (!_disposed) notifyListeners();
        }
      });
      if (sha256.convert(await _boundedBytes(fs.read(staged))) != digest) {
        throw StateError('Remote edit staging verification failed');
      }
      if (sha256.convert(await _readRemote()) != _baseline) {
        throw const _RemoteEditConflict();
      }
      if (_disposed) return;
      await fs.rename(staged, remotePath);
      renamed = true;
    } finally {
      // Only remove our random staging path, never the destination.
      try {
        if (!renamed && await fs.kind(staged) == false) {
          await fs.deleteFile(staged);
        }
      } catch (_) {
        // The original and local working copy remain available if offline.
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class _RemoteEditConflict implements Exception {
  const _RemoteEditConflict();
}
