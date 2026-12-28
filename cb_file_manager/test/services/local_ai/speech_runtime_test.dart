import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cb_file_manager/services/local_ai/speech_runtime.dart';
import 'package:cb_file_manager/services/media/gguf_speech_server.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('queue uploads two slices at a time and keeps media order', () async {
    final parts = [
      for (var i = 0; i < 3; i++)
        {'start_ms': i * 1000, 'end_ms': i * 1000 + 900},
    ];
    final pending = <Completer<String>>[];
    final result = GgufSpeechServer.transcribeSlices(parts, (part) {
      final c = Completer<String>();
      pending.add(c);
      return c.future;
    }, pipeline: true);
    expect(pending, hasLength(2));
    pending[1].complete('second');
    pending.first.complete('first');
    await Future<void>.delayed(Duration.zero);
    expect(pending, hasLength(3));
    pending.last.complete('');
    expect(await result, [
      {...parts.first, 'text': 'first'},
      {...parts[1], 'text': 'second'},
    ]);
  });

  test(
    'a failed upload rejects the entire group before the next one',
    () async {
      var calls = 0;
      await expectLater(
        GgufSpeechServer.transcribeSlices(
          List.filled(5, const <String, int>{}),
          (_) async {
            if (++calls == 2) throw const FormatException('broken clip');
            return 'ok';
          },
          pipeline: true,
        ),
        throwsFormatException,
      );
      expect(calls, 2);
    },
  );

  test('interactive speech sends only one upload at a time', () async {
    var inFlight = 0;
    await GgufSpeechServer.transcribeSlices(
      List.filled(3, const <String, int>{}),
      (_) async {
        expect(++inFlight, 1);
        await Future<void>.delayed(Duration.zero);
        inFlight--;
        return '';
      },
      pipeline: false,
    );
  });

  test('queue ignores an incomplete CUDA installation', () async {
    final root = await Directory.systemTemp.createTemp('cb-cuda-');
    addTearDown(() => root.delete(recursive: true));
    final dir = '${root.path}/speech-runtime/b13718-windows_x64-cuda13';
    for (final file in [
      'llama-server.exe',
      'llama-server-impl.dll',
      'ggml-cuda.dll',
      'cublas64_13.dll',
      'cudart64_13.dll',
    ]) {
      await File('$dir/$file').create(recursive: true);
    }
    expect(await SpeechRuntime.installedCuda(support: root), isNull);
    await File('$dir/cublasLt64_13.dll').create();
    expect(
      File((await SpeechRuntime.installedCuda(support: root))!).uri,
      File('$dir/llama-server.exe').uri,
    );
  }, skip: !SpeechRuntime.supportsGpu);

  Stream<List<int>> events(List<String> fragments, {String? done}) async* {
    for (final delta in fragments) {
      yield utf8.encode(
        'data: ${jsonEncode({'type': 'transcript.text.delta', 'delta': delta})}\n\n',
      );
    }
    if (done != null) {
      yield utf8.encode(
        'data: ${jsonEncode({'type': 'transcript.text.done', 'text': done})}\n\n',
      );
    }
  }

  test(
    'runaway speech stops early, retains the prefix and accepts the next clip',
    () async {
      var count = 0;
      final loop = events(['こんにちは。', ...List.filled(1932, 'あ')]).map((bytes) {
        count++;
        return bytes;
      });
      expect(await GgufSpeechServer.readTranscript(loop), 'こんにちは。');
      expect(count, lessThan(30));
      expect(
        await GgufSpeechServer.readTranscript(events(List.filled(200, 'あい'))),
        isEmpty,
      );
      const normal = 'はい、はい、わかりました。';
      expect(
        await GgufSpeechServer.readTranscript(events([normal], done: normal)),
        normal,
      );
    },
  );

  test('a broken transcription stream is not mistaken for silence', () async {
    await expectLater(
      GgufSpeechServer.readTranscript(events(['unfinished'])),
      throwsFormatException,
    );
    expect(
      await GgufSpeechServer.readTranscript(events([], done: '')),
      isEmpty,
    );
  });

  test('the recognizer never accumulates prompts between clips', () {
    for (final gpu in [true, false]) {
      final args = GgufSpeechServer.serverArguments(
        model: 'decoder.gguf',
        projector: 'encoder.gguf',
        port: 1234,
        apiKey: 'key',
        gpu: gpu,
      );
      expect(args[args.indexOf('--cache-ram') + 1], '0');
      expect(args[args.indexOf('--parallel') + 1], '1');
      expect(args[args.indexOf('-ngl') + 1], gpu ? '99' : '0');
      expect(args, isNot(contains('CUDA0')));
    }
    final cuda = GgufSpeechServer.serverArguments(
      model: 'decoder.gguf',
      projector: 'encoder.gguf',
      port: 1234,
      apiKey: 'key',
      gpu: true,
      cuda: true,
    );
    expect(cuda[cuda.indexOf('--device') + 1], 'CUDA0');
    expect(cuda[cuda.indexOf('--cache-ram') + 1], '0');
  });

  test('recognition WAV retains PCM16 samples at 16 kHz mono', () {
    final pcm = Uint8List.fromList([0, 128, 255, 127]);
    final wav = GgufSpeechServer.wav(pcm);
    final data = ByteData.sublistView(wav);
    expect(String.fromCharCodes(wav.take(4)), 'RIFF');
    expect(data.getUint32(4, Endian.little), wav.length - 8);
    expect(data.getUint16(22, Endian.little), 1);
    expect(data.getUint32(24, Endian.little), 16000);
    expect(data.getUint16(34, Endian.little), 16);
    expect(data.getUint32(40, Endian.little), pcm.length);
    expect(wav.sublist(44), pcm);
  });

  test('a missing speech encoder fails before starting the runtime', () async {
    final server = GgufSpeechServer();
    addTearDown(server.stop);
    await expectLater(
      server.start('ggml-org/Qwen3-ASR-0.6B-GGUF', 'missing/decoder.gguf'),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          contains('encoder'),
        ),
      ),
    );
  });

  if (!SpeechRuntime.supported) return;
  test(
    'Vulkan is isolated from old CPU installs and supports offline fallback',
    () async {
      final root = await Directory.systemTemp.createTemp('cb-asr-upgrade-');
      addTearDown(() => root.delete(recursive: true));
      final cpu = File(
        '${root.path}/speech-runtime/b13718-windows_x64/llama-server.exe',
      );
      final gpu = File(
        '${root.path}/speech-runtime/b13718-windows_x64-vulkan/llama-server.exe',
      );
      await cpu.create(recursive: true);
      final offline = MockClient((request) async {
        expect(
          request.url.pathSegments.last,
          'llama-b13718-bin-win-vulkan-x64.zip',
        );
        return http.Response('', 503);
      });
      expect(SpeechRuntime.downloadBytes, 31191918);
      await expectLater(
        SpeechRuntime.ensure(support: root, client: offline),
        throwsA(isA<HttpException>()),
      );
      Future<String> resolve(bool gpu) async => File(
        await SpeechRuntime.ensure(
          support: root,
          client: offline,
          preferGpu: gpu,
        ),
      ).absolute.uri.toString();
      expect(await resolve(false), cpu.absolute.uri.toString());
      await gpu.create(recursive: true);
      expect(await resolve(true), gpu.absolute.uri.toString());
      expect(await resolve(false), cpu.absolute.uri.toString());
      await cpu.delete();
      expect(await resolve(false), gpu.absolute.uri.toString());
    },
    skip: !SpeechRuntime.supportsGpu,
  );

  test('rejects a corrupt runtime before installing or starting it', () async {
    final root = await Directory.systemTemp.createTemp('cb-speech-');
    addTearDown(() => root.delete(recursive: true));
    final client = MockClient((request) async {
      expect(request.url.host, 'github.com');
      expect(request.headers.containsKey('Authorization'), isFalse);
      return http.Response.bytes(Uint8List(SpeechRuntime.downloadBytes), 200);
    });
    addTearDown(client.close);
    await expectLater(
      SpeechRuntime.ensure(support: root, client: client),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('checksum'),
        ),
      ),
    );
    expect(
      await root.list(recursive: true).where((e) => e is File).toList(),
      isEmpty,
    );
  });
}
