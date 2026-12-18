import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';

import '../../utils/app_logger.dart';
import '../tags/file_operation_tags.dart';

/// Helper class for Windows-native file operations with progress dialog
class WindowsFileOperations {
  static const MethodChannel _channel = MethodChannel(
    'cb_file_manager/file_operations',
  );

  /// Check if native Windows file operations are available
  static bool get isAvailable => Platform.isWindows;

  /// Copy files/folders to destination using Windows native IFileOperation
  /// This shows the native Windows copy progress dialog
  static Future<bool> copyItems({
    required List<String> sources,
    required String destination,
  }) async {
    if (!isAvailable || sources.isEmpty) {
      return false;
    }

    try {
      return await transferItems(
        sources: sources,
        destination: destination,
        isMove: false,
      );
    } catch (e) {
      return false;
    }
  }

  /// Move files/folders to destination using Windows native IFileOperation
  /// This shows the native Windows move progress dialog
  static Future<bool> moveItems({
    required List<String> sources,
    required String destination,
  }) async {
    if (!isAvailable || sources.isEmpty) {
      return false;
    }

    try {
      return await transferItems(
        sources: sources,
        destination: destination,
        isMove: true,
      );
    } catch (e) {
      return false;
    }
  }

  /// Transfer files and reconcile tags for each item actually completed by the
  /// shell, including partial completion and names chosen in conflict dialogs.
  static Future<bool> transferItems({
    required List<String> sources,
    required String destination,
    required bool isMove,
  }) async {
    final tags = await FileOperationTags.capture(sources);
    final result = await _channel.invokeMapMethod<String, dynamic>(
      isMove ? 'moveItems' : 'copyItems',
      {'sources': sources, 'destination': destination, 'returnResults': true},
    );
    final items = result?['items'] as List? ?? const [];
    await tags.applyCompleted({
      for (final item in items)
        item['source'] as String: item['destination'] as String,
    }, isMove: isMove);
    return result?['success'] == true;
  }

  /// Delete files/folders using Windows native IFileOperation in a single
  /// batched call. When [permanent] is false the items are sent to the
  /// Recycle Bin (FOF_ALLOWUNDO). [silent] hides progress/error UI;
  /// [requireElevation] runs the operation in a UAC-approved native helper
  /// unless the current process already has an elevated token.
  ///
  /// This is dramatically faster than spawning powershell.exe per file.
  ///
  /// With [onProgress], the running operation is read every
  /// [progressInterval]. [timeout] is then not a limit on the whole call,
  /// which a large folder exceeds while working normally, but on how long the
  /// Shell may go without reporting anything.
  static Future<bool> deleteItems({
    required List<String> sources,
    bool permanent = false,
    bool silent = true,
    bool requireElevation = false,
    Duration? timeout,
    void Function(String path, Object error)? onError,
    void Function(ShellDeleteProgress progress)? onProgress,
  }) async {
    if (sources.isEmpty) {
      return false;
    }

    try {
      final action = permanent ? 'permanent delete' : 'move to Recycle Bin';
      // UAC may wait for the user, and the helper can still delete after a
      // client-side timeout. Wait for its actual result instead.
      final effectiveTimeout = requireElevation ? null : timeout;
      // The elevated helper is another process and reports nothing.
      final progressId = onProgress == null || requireElevation
          ? null
          : _newProgressId();
      final stopwatch = Stopwatch()..start();
      AppLogger.info(
        '[WindowsFileOperations] Starting $action | count=${sources.length} | silent=$silent | requireElevation=$requireElevation | first=${sources.first}'
        '${sources.length > 1 ? ' | last=${sources.last}' : ''}',
      );
      final nativeCall = _channel.invokeMethod<dynamic>('deleteItems', {
        'sources': sources,
        'permanent': permanent,
        'silent': silent,
        'requireElevation': requireElevation,
        if (onError != null) 'returnResults': true,
        if (effectiveTimeout != null && progressId == null)
          'timeoutMs': effectiveTimeout.inMilliseconds,
        'progressId': ?progressId,
      });
      // Dart-side guard: if the native side hangs (COM deadlock, OneDrive
      // log file blocked indefinitely, etc.), fail fast instead of
      // freezing the UI on the await.
      final result = await (progressId != null
          ? _followDelete(
              nativeCall,
              progressId: progressId,
              onProgress: onProgress!,
              stallTimeout: effectiveTimeout,
            )
          : effectiveTimeout == null
          ? nativeCall
          : nativeCall.timeout(
              effectiveTimeout + const Duration(milliseconds: 750),
              onTimeout: () {
                AppLogger.warning(
                  '[WindowsFileOperations] Timed out waiting for native deleteItems response | count=${sources.length} | permanent=$permanent | timeoutMs=${effectiveTimeout.inMilliseconds} | first=${sources.first}',
                );
                return false;
              },
            ));
      stopwatch.stop();
      final ok = result is Map ? result['success'] == true : result == true;
      if (result is Map && onError != null) {
        for (final item in result['items'] as List? ?? const []) {
          final path = item['source'] as String;
          final code = item['errorCode'] as int;
          onError(
            path,
            FileSystemException(
              'Windows delete failed',
              path,
              OSError('Windows delete failed', code),
            ),
          );
        }
      }
      AppLogger.info(
        '[WindowsFileOperations] Finished $action | count=${sources.length} | requireElevation=$requireElevation | ok=$ok | elapsedMs=${stopwatch.elapsedMilliseconds} | first=${sources.first}',
      );
      return ok;
    } catch (e, st) {
      AppLogger.error(
        '[WindowsFileOperations] Failed native delete call | count=${sources.length} | permanent=$permanent | first=${sources.first}',
        error: e,
        stackTrace: st,
      );
      return false;
    }
  }

  static const Duration progressInterval = Duration(milliseconds: 100);

  static int _progressSequence = 0;

  /// Unique across isolates: the Disk Cleaner deletes from its own.
  static String _newProgressId() =>
      '${DateTime.now().microsecondsSinceEpoch}-'
      '${math.Random().nextInt(1 << 32)}-${_progressSequence++}';

  /// Waits for [call] while reading its progress. Polled because background
  /// isolates cannot receive platform messages, only replies.
  static Future<dynamic> _followDelete(
    Future<dynamic> call, {
    required String progressId,
    required void Function(ShellDeleteProgress progress) onProgress,
    required Duration? stallTimeout,
  }) async {
    const pending = Object();
    final clock = Stopwatch()..start();
    var ticks = -1;
    var lastTick = Duration.zero;
    Duration? countingTook;
    while (true) {
      final result = await call.timeout(
        progressInterval,
        onTimeout: () => pending,
      );
      if (!identical(result, pending)) return result;

      ShellDeleteProgress? progress;
      try {
        final raw = await _channel.invokeMapMethod<String, dynamic>(
          'deleteProgress',
          progressId,
        );
        if (raw != null) progress = ShellDeleteProgress._fromMap(raw);
      } on PlatformException catch (_) {
        // Progress is informative; the delete itself decides the outcome.
      } on MissingPluginException catch (_) {
        // As above.
      }
      final now = clock.elapsed;
      if (progress != null) {
        if (progress.ticks != ticks) {
          ticks = progress.ticks;
          lastTick = now;
        }
        if (!progress.isCounting) countingTook ??= now;
        onProgress(progress);
      }
      if (stallTimeout == null) continue;
      // Moving a counted folder is one silent step that takes a few times as
      // long as counting it did.
      final allowed = countingTook == null || countingTook * 10 < stallTimeout
          ? stallTimeout
          : countingTook * 10;
      if (now - lastTick > allowed) {
        AppLogger.warning(
          '[WindowsFileOperations] Native deleteItems stopped reporting | silentMs=${(now - lastTick).inMilliseconds} | allowedMs=${allowed.inMilliseconds}',
        );
        return false;
      }
    }
  }

  /// Enumerate the Windows Recycle Bin via the native Shell COM API.
  ///
  /// When [offset]/[limit] are provided, only that slice is returned in
  /// `items`. `total` always reflects the full size of the bin so the
  /// caller can drive a paged/lazy load.
  ///
  /// Returns `null` if the native method channel is unavailable or fails.
  /// Callers should fall back to a PowerShell-based enumeration in that
  /// case.
  static Future<RecycleBinNativeResult?> enumerateRecycleBin({
    int offset = 0,
    int? limit,
  }) async {
    if (!isAvailable) {
      return null;
    }
    try {
      final stopwatch = Stopwatch()..start();
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'enumerateRecycleBin',
        {if (offset > 0) 'offset': offset, 'limit': ?limit},
      );
      stopwatch.stop();
      if (raw == null) {
        AppLogger.warning(
          '[WindowsFileOperations] Native enumerateRecycleBin returned null',
        );
        return null;
      }
      final rawItems = raw['items'];
      final totalRaw = raw['total'];
      final total = totalRaw is int
          ? totalRaw
          : totalRaw is num
          ? totalRaw.toInt()
          : 0;
      final items = (rawItems is List)
          ? rawItems
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList(growable: false)
          : const <Map<String, dynamic>>[];
      AppLogger.info(
        '[WindowsFileOperations] Native enumerateRecycleBin finished | offset=$offset | limit=$limit | returned=${items.length} | total=$total | elapsedMs=${stopwatch.elapsedMilliseconds}',
      );
      return RecycleBinNativeResult(items: items, total: total);
    } on MissingPluginException {
      // Build does not include the new handler yet — let the caller fall
      // back gracefully.
      return null;
    } catch (e, st) {
      AppLogger.error(
        '[WindowsFileOperations] Native enumerateRecycleBin failed: $e',
        error: e,
        stackTrace: st,
      );
      return null;
    }
  }
}

/// What the Shell has reported about a running delete.
class ShellDeleteProgress {
  /// Callbacks received so far. While counting, about one per entry.
  final int ticks;

  /// Shell work units, zero or still growing while it counts; [done] of them
  /// are finished.
  final int total;
  final int done;

  /// Targets finished, in the order they were requested.
  final int completed;

  /// The path being deleted; empty while the Shell is still counting.
  final String currentPath;

  const ShellDeleteProgress({
    this.ticks = 0,
    this.total = 0,
    this.done = 0,
    this.completed = 0,
    this.currentPath = '',
  });

  ShellDeleteProgress._fromMap(Map<String, dynamic> map)
    : ticks = map['ticks'] as int,
      total = map['total'] as int,
      done = map['done'] as int,
      completed = map['completed'] as int,
      currentPath = map['current'] as String;

  /// The Shell reads every target before it deletes the first one.
  bool get isCounting => completed == 0 && done == 0 && currentPath.isEmpty;

  /// Entries found inside the targets so far.
  int get counted => math.max(ticks, total);
}

/// Native enumerate-recycle-bin result. Records would be cleaner here but
/// the project's SDK constraint is `>=2.15.0`, which predates record types.
class RecycleBinNativeResult {
  final List<Map<String, dynamic>> items;
  final int total;

  const RecycleBinNativeResult({required this.items, required this.total});
}
