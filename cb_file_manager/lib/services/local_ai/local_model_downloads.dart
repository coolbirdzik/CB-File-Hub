import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../models/local_ai/local_ai_advisor_model.dart';
import 'local_ai_advisor_service.dart';

/// One model download, in progress or failed.
class LocalModelDownload {
  final HuggingFaceModelEntry entry;
  int downloadedBytes = 0;
  int totalBytes;

  /// Set when the download failed; it stays listed so the user sees why.
  String? error;
  bool _cancelRequested = false;
  final _cancelled = Completer<void>();
  final _samples = <(int, int)>[(0, 0)];
  Timer? _ticker;
  int _bytesPerSecond = 0;

  /// Average over the last two seconds of this transfer, including stalls.
  /// The installer reports cumulative bytes across runtime and model files.
  void _sample(int elapsedMs) {
    if (elapsedMs <= _samples.last.$1) return;
    while (_samples.length > 1 && _samples[1].$1 <= elapsedMs - 2000) {
      _samples.removeAt(0);
    }
    final (start, bytes) = _samples.first;
    _bytesPerSecond = ((downloadedBytes - bytes) * 1000 / (elapsedMs - start))
        .round();
    _samples.add((elapsedMs, downloadedBytes));
  }

  String get speedLabel {
    final rate = _bytesPerSecond;
    if (rate < 1024) return '$rate B/s';
    if (rate < 1024 * 1024) return '${(rate / 1024).toStringAsFixed(1)} KB/s';
    return '${(rate / (1024 * 1024)).toStringAsFixed(1)} MB/s';
  }

  String get progressLabel => [
    if (progress case final fraction?) '${(fraction * 100).toInt()}%',
    speedLabel,
  ].join(' · ');

  LocalModelDownload(this.entry) : totalBytes = entry.sizeBytes ?? 0;

  bool get failed => error != null;

  /// Fraction downloaded, or null while the size is unknown.
  double? get progress =>
      totalBytes > 0 ? (downloadedBytes / totalBytes).clamp(0.0, 1.0) : null;
}

/// Model downloads that run in the background, independent of any screen, so
/// the user can close the installer or leave Settings while a model loads.
class LocalModelDownloads extends ChangeNotifier {
  final LocalAiAdvisorService _service;
  final _downloads = <String, LocalModelDownload>{};
  final _completed = StreamController<HuggingFaceModelEntry>.broadcast();
  bool _disposed = false;

  /// Minimum gap between progress notifications; a download reports every
  /// network chunk.
  static const progressInterval = Duration(milliseconds: 200);

  LocalModelDownloads(this._service);

  /// Downloads in start order, failed ones included.
  List<LocalModelDownload> get downloads => _downloads.values.toList();

  LocalModelDownload? operator [](String catalogId) => _downloads[catalogId];

  bool isDownloading(String catalogId) {
    final download = _downloads[catalogId];
    return download != null && !download.failed;
  }

  /// Fires with each model once it is installed.
  Stream<HuggingFaceModelEntry> get onCompleted => _completed.stream;

  /// Starts downloading [entry] unless it is already downloading. A failed
  /// download of the same model is retried.
  void start(HuggingFaceModelEntry entry) {
    if (isDownloading(entry.id)) return;
    final download = LocalModelDownload(entry);
    _downloads[entry.id] = download;
    notifyListeners();
    unawaited(_run(download));
  }

  /// Stops a running download, or clears a failed one from the list.
  void cancel(String catalogId) {
    final download = _downloads[catalogId];
    if (download == null) return;
    if (download.failed) {
      _downloads.remove(catalogId);
      notifyListeners();
    } else {
      download._cancelRequested = true;
      download._ticker?.cancel();
      if (!download._cancelled.isCompleted) download._cancelled.complete();
    }
  }

  Future<void> _run(LocalModelDownload download) async {
    final clock = Stopwatch()..start();
    download._ticker = Timer.periodic(progressInterval, (_) {
      final previous = download._samples.last.$2;
      final rate = download._bytesPerSecond;
      download._sample(clock.elapsedMilliseconds);
      if (previous != download.downloadedBytes ||
          rate != download._bytesPerSecond) {
        notifyListeners();
      }
    });
    try {
      await _service.installModel(
        download.entry,
        isCancelled: () => download._cancelRequested,
        cancelSignal: download._cancelled.future,
        onProgress: (progress) {
          download
            ..downloadedBytes = progress.downloadedBytes
            ..totalBytes = progress.totalBytes;
        },
      );
      _downloads.remove(download.entry.id);
      if (!_disposed) _completed.add(download.entry);
    } on LocalModelDownloadCancelled {
      _downloads.remove(download.entry.id);
    } catch (e) {
      download.error = e.toString();
    } finally {
      download._ticker?.cancel();
    }
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final download in _downloads.values) {
      download._ticker?.cancel();
      download._cancelRequested = true;
      if (!download._cancelled.isCompleted) download._cancelled.complete();
    }
    _completed.close();
    super.dispose();
  }
}
