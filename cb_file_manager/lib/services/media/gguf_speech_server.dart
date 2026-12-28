import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:path/path.dart' as p;

import '../local_ai/speech_runtime.dart';
import '../local_ai/model_placement.dart';
import '../local_ai/subtitle_model_catalog.dart';
import '../local_ai/windows_process_reaper.dart';
import 'subtitle_repetition.dart';

/// One loopback-only recognizer per leased subtitle worker. The native
/// decoder keeps media handles and performs VAD, this server only sees WAV.
class GgufSpeechServer {
  final _client = IOClient(HttpClient()..findProxy = (_) => 'DIRECT');
  final _key = _newKey();
  static String _newKey() {
    final random = Random.secure();
    return base64Url.encode(List<int>.generate(32, (_) => random.nextInt(256)));
  }

  final void Function(Process)? onProcessStarted;
  final bool gpu;
  final bool batch;
  final String? cudaBinary;
  final bool background;
  ModelPlacement _placement = const ModelPlacement(ModelDevice.loading);
  ModelPlacement get placement => _stopped || _exited
      ? const ModelPlacement(ModelDevice.unloaded)
      : _placement;
  GgufSpeechServer({
    this.onProcessStarted,
    this.cudaBinary,
    this.batch = false,
    this.gpu = false,
    this.background = true,
  });
  Process? _process;
  Future<Process>? _launch;
  late final Uri _url;
  bool _stopped = false;
  final _cancelDownload = Completer<void>();
  bool _exited = false;
  String _diagnostic = '';

  Future<void> start(String id, String model, {Directory? support}) async {
    final projector = SubtitleModelCatalog.projectors[id]!;
    final sidecar = File(p.join(p.dirname(model), projector.name));
    if (!await sidecar.exists() || await sidecar.length() != projector.size) {
      throw StateError('Missing audio encoder. Reinstall the speech model.');
    }
    if (_stopped) throw StateError('Subtitle processing cancelled');
    final binary =
        cudaBinary ??
        await SpeechRuntime.ensure(
          support: support,
          preferGpu: gpu,
          cancelSignal: _cancelDownload.future,
        );
    final address = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    _url = Uri.parse('http://127.0.0.1:${address.port}');
    await address.close();
    if (_stopped) throw StateError('Subtitle processing cancelled');
    final process = await (_launch = Process.start(
      binary,
      serverArguments(
        model: model,
        projector: sidecar.path,
        port: _url.port,
        apiKey: _key,
        gpu: gpu,
        cuda: cudaBinary != null,
      ),
      workingDirectory: p.dirname(binary),
    ));
    _process = process;
    if (_stopped) {
      process.kill();
      throw StateError('Subtitle processing cancelled');
    }
    if (Platform.isWindows) {
      WindowsProcessReaper.instance.assignProcess(
        process.pid,
        background: background,
      );
    }
    onProcessStarted?.call(process);
    unawaited(process.stdout.drain<void>());
    final report = LlamaLoadReport();
    const decoder = Utf8Decoder(allowMalformed: true);
    process.stderr.listen((bytes) {
      // Keep draining after startup, or a full pipe blocks recognition. This
      // runs on the UI isolate, so request logs are dropped undecoded.
      if (_placement.device != ModelDevice.loading) return;
      final text = decoder.convert(bytes);
      report.add(text);
      _diagnostic += text.replaceAll(_key, '***');
      if (_diagnostic.length > 600) {
        _diagnostic = _diagnostic.substring(_diagnostic.length - 600);
      }
    });
    unawaited(process.exitCode.then((_) => _exited = true));
    final clock = Stopwatch()..start();
    while (!_stopped &&
        !_exited &&
        clock.elapsed < const Duration(minutes: 3)) {
      try {
        final response = await _client
            .get(
              _url.resolve('/health'),
              headers: {'Authorization': 'Bearer $_key'},
            )
            .timeout(const Duration(seconds: 2));
        if (response.statusCode == 200 && !_exited && !_stopped) {
          _placement = report.finish(requestedGpu: gpu);
          if (cudaBinary != null &&
              (_placement.device != ModelDevice.gpu ||
                  _placement.encoder?.startsWith('CUDA') != true)) {
            throw StateError('CUDA did not offload both speech models');
          }
          return;
        }
      } on Exception {
        if (_stopped) break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 125));
    }
    throw StateError('Speech server could not start. $_diagnostic');
  }

  static List<String> serverArguments({
    required String model,
    required String projector,
    required int port,
    required String apiKey,
    required bool gpu,
    bool cuda = false,
  }) => [
    '-m',
    model,
    '--mmproj',
    projector,
    '--host',
    '127.0.0.1',
    '--port',
    '$port',
    '--api-key',
    apiKey,
    '-ngl',
    gpu ? '99' : '0',
    if (cuda) ...['--device', 'CUDA0'],
    if (!gpu && SpeechRuntime.supportsGpu) ...[
      '--device',
      'none',
      '--no-mmproj-offload',
    ],
    '--parallel',
    '1',
    '--ctx-size',
    '2048',
    // Every clip is different, so a saved prompt is never reused. The default
    // cache (8 GB) keeps thousands of them, then searches and logs the whole
    // list on every request. A queue worker lives for hours, so recognition
    // became slower with each clip.
    '--cache-ram',
    '0',
    // A VAD slice spans at most 8.8 seconds. Never decode the entire
    // remaining context if the model fails to emit an end token.
    '--predict',
    '192',
    '--threads',
    '${min(4, Platform.numberOfProcessors)}',
    '--offline',
    // Level 4 is the lowest that reports the layers and encoder device read
    // by [LlamaLoadReport].
    '--verbosity',
    '4',
    '--no-ui',
  ];

  // Native pipe carries 16 kHz mono signed little-endian PCM.
  static Uint8List wav(Uint8List samples) {
    final data = ByteData(44 + samples.length);
    void u32(int offset, int value) =>
        data.setUint32(offset, value, Endian.little);
    void u16(int offset, int value) =>
        data.setUint16(offset, value, Endian.little);
    final bytes = data.buffer.asUint8List();
    bytes.setAll(0, 'RIFF'.codeUnits);
    u32(4, bytes.length - 8);
    bytes.setAll(8, 'WAVEfmt '.codeUnits);
    u32(16, 16);
    u16(20, 1);
    u16(22, 1);
    u32(24, 16000);
    u32(28, 32000);
    u16(32, 2);
    u16(34, 16);
    bytes.setAll(36, 'data'.codeUnits);
    u32(40, samples.length);
    bytes.setAll(44, samples);
    return bytes;
  }

  /// Returning early cancels the response subscription. The server can
  /// release its single slot without generating the rest of a loop.
  static Future<String> readTranscript(Stream<List<int>> bytes) async {
    final lines = bytes.transform(utf8.decoder).transform(const LineSplitter());
    var partial = '';
    await for (final line in lines) {
      if (!line.startsWith('data:')) continue;
      final payload = line.substring(5).trim();
      if (payload == '[DONE]') break;
      final event = jsonDecode(payload) as Map<String, dynamic>;
      if (event['type'] == 'transcript.text.done') {
        final text = (event['text'] as String).trim();
        return beforeSubtitleLoop(text) ?? text;
      }
      if (event['type'] == 'transcript.text.delta') {
        partial += event['delta'] as String;
        final prefix = beforeSubtitleLoop(partial);
        if (prefix != null) return prefix;
      }
    }
    // A broken connection must not commit an incomplete chunk to the cache.
    throw const FormatException('Incomplete speech transcription');
  }

  Future<Map<String, dynamic>> recognize(
    Map<String, dynamic> audio,
    Map<String, Object?> command,
  ) async {
    final watch = Stopwatch()..start();
    final source = command['language'] as String? ?? 'auto';
    final language = source == 'auto'
        ? command['language_hint'] as String? ?? 'auto'
        : source;
    Future<String> transcribe(Map part) async {
      if (_stopped || _exited) throw StateError('Speech server exited');
      final request =
          http.MultipartRequest(
              'POST',
              _url.resolve('/v1/audio/transcriptions'),
            )
            ..followRedirects = false
            ..headers['Authorization'] = 'Bearer $_key'
            ..fields['temperature'] = '0'
            ..fields['stream'] = 'true'
            ..fields['response_format'] = 'json'
            ..files.add(
              http.MultipartFile.fromBytes(
                'file',
                wav(base64Decode(part['pcm'] as String)),
                filename: 'clip.wav',
                contentType: http.MediaType('audio', 'wav'),
              ),
            );
      if (language != 'auto') request.fields['language'] = language;
      final response = await _client
          .send(request)
          .timeout(const Duration(minutes: 3));
      if (response.statusCode != 200) {
        await response.stream.drain<void>();
        throw HttpException(
          'Speech recognition failed (${response.statusCode})',
        );
      }
      return readTranscript(
        response.stream,
      ).timeout(const Duration(minutes: 3));
    }

    final segments = await transcribeSlices(
      (audio['segments'] as List).cast<Map>(),
      transcribe,
      pipeline: batch && gpu,
    );
    return {
      ...audio,
      'segments': segments,
      'backend': switch (placement.device) {
        ModelDevice.gpu => cudaBinary == null ? 'vulkan' : 'cuda',
        ModelDevice.mixed => 'mixed',
        ModelDevice.cpu || ModelDevice.fallback => 'cpu',
        _ => 'unknown',
      },
      'language': language,
      'timings': {
        ...audio['timings'] as Map,
        'asr_ms': watch.elapsedMilliseconds,
      },
    };
  }

  /// Encoder-decoder models run a single llama.cpp slot. Overlap WAV upload
  /// with decoding, without concatenating clips or changing VAD boundaries.
  static Future<List<Map<String, dynamic>>> transcribeSlices(
    List<Map> parts,
    Future<String> Function(Map part) transcribe, {
    required bool pipeline,
  }) async {
    final segments = <Map<String, dynamic>>[];
    final width = pipeline ? 2 : 1;
    for (var i = 0; i < parts.length; i += width) {
      final group = parts.getRange(i, min(i + width, parts.length));
      final texts = await Future.wait(group.map(transcribe), eagerError: true);
      for (var j = 0; j < texts.length; j++) {
        final part = parts[i + j];
        if (texts[j].isNotEmpty) {
          segments.add({
            'start_ms': part['start_ms'],
            'end_ms': part['end_ms'],
            'text': texts[j],
          });
        }
      }
    }
    return segments;
  }

  Future<void> stop() async {
    _stopped = true;
    if (!_cancelDownload.isCompleted) _cancelDownload.complete();
    _client.close();
    final child = _process ?? await _launch;
    if (child == null) return;
    child.kill();
    try {
      await child.exitCode.timeout(const Duration(seconds: 3));
    } on TimeoutException {
      child.kill(ProcessSignal.sigkill);
      await child.exitCode.timeout(const Duration(seconds: 5));
    }
  }
}
