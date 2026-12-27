import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'mobile_subtitle_worker.dart';

/// ML Kit shares a single on-device pack for each non-English language.
/// Keep SDK-managed files separate from the application's GGUF registry.
class MobileTranslationPacks extends ChangeNotifier {
  static final instance = MobileTranslationPacks();
  static const name = 'Google ML Kit';
  static const id = 'mlkit/translate-v1';

  Set<String> available = {};
  Set<String> installed = {};
  final busy = <String>{};
  static const progressChannel = MethodChannel(
    'cb_file_manager/translation_progress',
  );
  final _transfers = <String, _PackTransfer>{};
  Timer? _timer;
  bool _polling = false;
  bool _disposed = false;

  bool downloading(String code) => _transfers.containsKey(code);
  double? progress(String code) => _transfers[code]?.progress;

  Future<void> _poll() async {
    if (_polling || _transfers.isEmpty) return;
    _polling = true;
    final snapshot = Map.of(_transfers);
    try {
      final values = await progressChannel.invokeMapMethod<String, num>(
        'progress',
        {'languages': snapshot.keys.toList()},
      );
      if (_disposed || values == null) return;
      var changed = false;
      for (final entry in snapshot.entries) {
        final value = values[entry.key];
        final transfer = entry.value;
        if (value == null ||
            !value.isFinite ||
            _transfers[entry.key] != transfer) {
          continue;
        }
        final fraction = value.toDouble().clamp(0.0, 1.0);
        if (fraction == transfer.progress || transfer.progress == 1) continue;
        transfer.progress = fraction;
        changed = true;
      }
      if (changed) notifyListeners();
    } on PlatformException {
      // Progress is optional. Only the download task can signal failure.
    } on MissingPluginException {
      _timer?.cancel();
      _timer = null;
    } finally {
      _polling = false;
    }
  }

  final errors = <String, String>{};
  String? loadError;
  Future<void>? _loading;
  final _changes = StreamController<String>.broadcast();
  Stream<String> get changes => _changes.stream;

  static Set<String> requiredFor(String source, String target) {
    if (source == target || target == 'und' || target == 'en') return {};
    return {if (source != 'auto' && source != 'en') source, target};
  }

  Set<String> get downloadable =>
      available.difference({'en', ...installed, ...busy});

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _changes.close();
    super.dispose();
  }

  Future<void> refresh() =>
      _loading ??= _read().whenComplete(() => _loading = null);

  Future<void> _read() async {
    try {
      final info = await MobileSubtitleWorker.channel
          .invokeMapMethod<String, dynamic>('languagePacks');
      available = (info!['available'] as List).cast<String>().toSet();
      installed = (info['installed'] as List).cast<String>().toSet();
      loadError = null;
    } catch (e) {
      loadError = e.toString();
    }
    if (!_disposed) notifyListeners();
  }

  Future<void> change(String code, {required bool remove}) async {
    if (_disposed || !busy.add(code)) return;
    if (!remove) {
      _transfers[code] = _PackTransfer();
      _timer ??= Timer.periodic(
        const Duration(milliseconds: 400),
        (_) => _poll(),
      );
    }
    errors.remove(code);
    notifyListeners();
    try {
      await MobileSubtitleWorker.channel.invokeMethod<void>(
        remove ? 'deletePack' : 'downloadPack',
        {'language': code},
      );
      if (_disposed) return;
      if (!remove) {
        _transfers[code]?.progress = 1;
        notifyListeners();
      }
      await _loading;
      await refresh();
      if (!_disposed &&
          loadError == null &&
          installed.contains(code) != remove) {
        _changes.add(code);
      }
    } catch (e) {
      errors[code] = e.toString();
    } finally {
      busy.remove(code);
      _transfers.remove(code);
      if (_transfers.isEmpty) {
        _timer?.cancel();
        _timer = null;
      }
      if (!_disposed) notifyListeners();
    }
  }
}

/// Identity prevents a delayed sample from overwriting a retry of the same pack.
class _PackTransfer {
  double? progress;
}
