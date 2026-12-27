import 'dart:async';
import 'dart:io';

import 'package:cb_native/cb_native.dart';

import '../../../helpers/files/file_type_registry.dart';
import '../../../ui/utils/file_type_utils.dart';
import '../../video_library_service.dart';
import 'subtitle_batch_models.dart';
import 'subtitle_batch_store.dart';

class SubtitleBatchScanReport {
  final int found;
  final int added;
  final int skippedExisting;
  const SubtitleBatchScanReport({
    this.found = 0,
    this.added = 0,
    this.skippedExisting = 0,
  });

  /// Found videos this rule had queued before.
  int get alreadyQueued => found - added - skippedExisting;

  SubtitleBatchScanReport operator +(SubtitleBatchScanReport other) =>
      SubtitleBatchScanReport(
        found: found + other.found,
        added: added + other.added,
        skippedExisting: skippedExisting + other.skippedExisting,
      );
}

/// Finds the local videos a rule covers and queues them.
class SubtitleBatchScanner {
  final SubtitleBatchStore store;
  final Future<List<String>> Function(int libraryId) libraryFiles;

  SubtitleBatchScanner({
    SubtitleBatchStore? store,
    Future<List<String>> Function(int libraryId)? libraryFiles,
  }) : store = store ?? SubtitleBatchStore.instance,
       libraryFiles = libraryFiles ?? VideoLibraryService().getLibraryFiles;

  /// Every matching video of [rule]; folders are listed asynchronously so a
  /// large tree does not block the UI.
  Future<List<String>> videos(SubtitleBatchRule rule) async {
    final found = <String>{};
    if (rule.folders.isNotEmpty) {
      final entries = await NativeFs.walk(
        roots: rule.folders,
        recursive: rule.recursive,
        parallel: true,
        extensionMode: NativeExtensionMode.lastDot,
        extensions: FileTypeRegistry.getExtensionsForCategory(
          FileCategory.video,
        ),
      ).onError<NativeJobException>((_, _) => null);
      if (entries != null) {
        for (final entry in entries) {
          if (rule.matches(entry.path)) found.add(entry.path);
        }
      } else {
        await _scanFolders(rule, found);
      }
    }
    for (final id in rule.libraryIds) {
      try {
        for (final path in await libraryFiles(id)) {
          if (_isLocal(path) && _accepts(rule, path)) found.add(path);
        }
      } catch (_) {
        // A removed library is not an error for the other sources.
      }
    }
    return found.toList()..sort();
  }

  Future<void> _scanFolders(SubtitleBatchRule rule, Set<String> found) async {
    for (final folder in rule.folders) {
      final dir = Directory(folder);
      if (!await dir.exists()) continue;
      await for (final entity
          in dir
              .list(recursive: rule.recursive, followLinks: false)
              .handleError((Object _) {})) {
        if (entity is File && _accepts(rule, entity.path)) {
          found.add(entity.path);
        }
      }
    }
  }

  static bool _accepts(SubtitleBatchRule rule, String path) =>
      FileTypeUtils.isVideoFile(path) && rule.matches(path);

  /// Generation and sidecar export need a local path; SMB/HTTP sources are
  /// not supported by the queue.
  static bool _isLocal(String path) =>
      !RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]+://').hasMatch(path);

  Future<SubtitleBatchScanReport> enqueueRule(
    SubtitleBatchRule rule, {
    required String appLanguage,
  }) async {
    final all = await videos(rule);
    final settings = await rule.resolveForQueue(appLanguage);
    return enqueuePaths(
      all,
      settings: settings,
      ruleId: rule.id,
      ruleName: rule.name,
    );
  }

  Future<SubtitleBatchScanReport> enqueuePaths(
    List<String> paths, {
    required SubtitleBatchSettings settings,
    int? ruleId,
    required String ruleName,
  }) async {
    // Videos that already have the subtitle are still listed under the
    // rule, as skipped, so every rule shows all of its videos.
    final existing =
        settings.skipExisting && settings.outputMode.writesAutomatically
        ? await _existingSidecars(paths, settings.targetLanguage)
        : const <String, String>{};
    final added = await store.enqueue(
      paths.where((path) => !existing.containsKey(path)),
      settings: settings,
      ruleId: ruleId,
      ruleName: ruleName,
    );
    await store.enqueue(
      existing.keys,
      settings: settings,
      ruleId: ruleId,
      ruleName: ruleName,
      status: SubtitleBatchStatus.skipped,
      outputs: existing,
      message: 'Subtitle already exists',
    );
    return SubtitleBatchScanReport(
      found: paths.length,
      added: added,
      skippedExisting: existing.length,
    );
  }

  // Bound the request size and keep the same candidate priority as a
  // single-video check, even when several sidecars exist.
  Future<Map<String, String>> _existingSidecars(
    List<String> paths,
    String language,
  ) async {
    final existing = <String, String>{};
    const batchSize = 256;
    for (var start = 0; start < paths.length; start += batchSize) {
      final batch = paths.skip(start).take(batchSize);
      final candidates = [
        for (final path in batch) subtitleSidecarCandidates(path, language),
      ];
      final matches = await NativeFs.filesExist(
        candidates.expand((group) => group).toList(),
      );
      var offset = 0;
      for (var i = 0; i < candidates.length; i++) {
        final path = paths[start + i];
        final group = candidates[i];
        for (var j = 0; j < group.length; j++) {
          if (matches?[offset + j] ?? await File(group[j]).exists()) {
            existing[path] = group[j];
            break;
          }
        }
        offset += group.length;
      }
    }
    return existing;
  }
}
