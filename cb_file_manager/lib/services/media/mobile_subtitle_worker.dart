import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import '../local_ai/model_placement.dart';
import 'subtitle_worker.dart';

/// Each playback/foreground batch session owns a native context. Native
/// loaders, decoders and inference run off the Flutter platform thread.
class MobileSubtitleWorker extends SubtitleWorker {
  static const channel = MethodChannel('cb_file_manager/mobile_subtitles');
  static bool get supported =>
      (Platform.isAndroid || Platform.isIOS) &&
      !const bool.fromEnvironment('CB_QUEST');

  static bool accepts(String? path) =>
      path != null &&
      (path.startsWith('/') ||
          path.startsWith('file:///') ||
          path.startsWith('content://'));

  static int _next = 0;
  final String _id = '${DateTime.now().microsecondsSinceEpoch}-${++_next}';
  bool _closed = false;
  bool _opened = false;

  @override
  ModelPlacement get placement => ModelPlacement(
    _closed
        ? ModelDevice.unloaded
        : _opened
        ? ModelDevice.cpu
        : ModelDevice.loading,
  );

  @override
  Future<void> start(String model) async {
    if (_closed || _opened) throw StateError('Invalid subtitle session');
    try {
      await channel
          .invokeMethod<void>('open', {'id': _id, 'model': model})
          .timeout(const Duration(minutes: 2));
      if (_closed) throw StateError('Subtitle processing cancelled');
      _opened = true;
    } catch (_) {
      await stop();
      rethrow;
    }
  }

  @override
  Future<Map<String, dynamic>> request(Map<String, Object?> command) async {
    if (_closed || !_opened) throw StateError('Subtitle session closed');
    final source = command['source'] as String?;
    if (command['command'] != 'transcribe' || !accepts(source)) {
      throw UnsupportedError('Mobile subtitles require a local video');
    }
    final response = await channel
        .invokeMethod<Object>('transcribe', {
          ...command,
          'id': _id,
          'source': source!.startsWith('file:///')
              ? Uri.parse(source).toFilePath()
              : source,
        })
        .timeout(SubtitleWorker.timeoutFor(command));
    if (_closed) throw StateError('Subtitle processing cancelled');
    final data = response is Uint8List
        ? jsonDecode(utf8.decode(response))
        : response;
    if (data is! Map || data['segments'] is! List) {
      throw const FormatException('Invalid mobile subtitle result');
    }
    // StandardMessageCodec decodes iOS dictionaries as Map<Object?, Object?>.
    return {
      if (data['language'] != null) 'language': data['language'] as String,
      'segments': [
        for (final segment in data['segments'] as List)
          Map<String, dynamic>.from(segment as Map),
      ],
    };
  }

  Future<String> translateCue(String text, String source, String target) async {
    if (_closed || !_opened) throw StateError('Subtitle session closed');
    final value = await channel
        .invokeMethod<String>('translateCue', {
          'id': _id,
          'text': text,
          'from': source,
          'to': target,
        })
        .timeout(const Duration(seconds: 30));
    if (_closed) throw StateError('Subtitle processing cancelled');
    if (value == null || value.trim().isEmpty) {
      throw const FormatException('Empty translation');
    }
    return value.trim();
  }

  @override
  Future<void> stop() async {
    if (_closed) return;
    _closed = true;
    try {
      await channel.invokeMethod<void>('close', {'id': _id});
    } on MissingPluginException {
      // Loading failed before the native channel was registered.
    }
  }
}
