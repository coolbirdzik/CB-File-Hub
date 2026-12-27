import 'dart:ffi' show Abi;
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// The bundled chat server predates cohere_asr_v2. Keep ASR independent
/// and share one pinned runtime across all GGUF speech models.
abstract final class SpeechRuntime {
  static const _version = 'b13718';
  static const _vulkan = {
    Abi.windowsX64: (
      'llama-b13718-bin-win-vulkan-x64.zip',
      31191918,
      '5d23e70dfc05201518b05ec7d5b3f475c8a068febf9faf86e79d6d717597f5af',
    ),
  };
  static const _assets = {
    Abi.macosArm64: (
      'llama-b13718-bin-macos-arm64.tar.gz',
      17924462,
      '51e7cdb802fd2cf885bee0ef85ae0af97c4d39527b25d0cc19825ac86fbfd852',
    ),
    Abi.linuxArm64: (
      'llama-b13718-bin-ubuntu-arm64.tar.gz',
      20265659,
      '1c5379eb3ff660da4472248c08b17ea96bba4b433c4350ce69fe2aa017d7891b',
    ),
    Abi.linuxX64: (
      'llama-b13718-bin-ubuntu-x64.tar.gz',
      24831735,
      '0aeb71e7a2227da4e52ce64b9af50a5eb7d232730f846cd3d586392cbd50e0ff',
    ),
    Abi.windowsArm64: (
      'llama-b13718-bin-win-cpu-arm64.zip',
      15610626,
      '6497a5d62c2417701ce5d7ec1080df771ca4f9cb6acee4f2d6c2785d67832ed9',
    ),
    Abi.windowsX64: (
      'llama-b13718-bin-win-cpu-x64.zip',
      27791604,
      'ca89c205048e38ec40f2408b8b9d1b5092db20c12e1ad4c71596c2c6f96a5c78',
    ),
  };
  static bool get supported => _assets.containsKey(Abi.current());
  static bool get supportsGpu => _vulkan.containsKey(Abi.current());
  static int get downloadBytes =>
      (_vulkan[Abi.current()] ?? _assets[Abi.current()])?.$2 ?? 0;

  /// CUDA is an optional, separately installed queue runtime. Never download
  /// hundreds of MB of driver libraries as part of a model load.
  static Future<String?> installedCuda({Directory? support}) async {
    if (Abi.current() != Abi.windowsX64) return null;
    final root = support ?? await getApplicationSupportDirectory();
    final dir = p.join(
      root.path,
      'speech-runtime',
      '$_version-windows_x64-cuda13',
    );
    for (final name in const [
      'llama-server.exe',
      'llama-server-impl.dll',
      'ggml-cuda.dll',
      'cublas64_13.dll',
      'cublasLt64_13.dll',
      'cudart64_13.dll',
    ]) {
      if (!await File(p.join(dir, name)).exists()) return null;
    }
    return p.join(dir, 'llama-server.exe');
  }

  static Future<String> ensure({
    bool preferGpu = true,
    Directory? support,
    Future<void>? cancelSignal,
    void Function(int)? progress,
    http.Client? client,
  }) async {
    final gpu = preferGpu && supportsGpu;
    final asset = gpu ? _vulkan[Abi.current()] : _assets[Abi.current()];
    if (asset == null) {
      throw UnsupportedError('No speech runtime for ${Abi.current()}');
    }
    final (name, length, digest) = asset;
    final root = support ?? await getApplicationSupportDirectory();
    final suffix = gpu ? '-vulkan' : '';
    final dir = Directory(
      p.join(root.path, 'speech-runtime', '$_version-${Abi.current()}$suffix'),
    );
    final binary = File(
      p.join(
        dir.path,
        Platform.isWindows ? 'llama-server.exe' : 'llama-server',
      ),
    );
    if (await binary.exists()) {
      return binary.path;
    }
    // A fresh Vulkan install also ships all CPU backends. On machines
    // without the old CPU package, fallback must work offline too.
    if (!gpu && supportsGpu) {
      final installed = File(
        p.join('${dir.path}-vulkan', p.basename(binary.path)),
      );
      if (await installed.exists()) return installed.path;
    }
    final downloader = client ?? http.Client();
    try {
      progress?.call(0);
      final url = Uri.https(
        'github.com',
        '/ggml-org/llama.cpp/releases/download/$_version/$name',
      );
      final response = await downloader.send(
        http.AbortableRequest('GET', url, abortTrigger: cancelSignal),
      );
      if (response.statusCode != 200) {
        await response.stream.drain<void>();
        throw HttpException(
          'ASR runtime download failed (${response.statusCode})',
          uri: url,
        );
      }
      final data = BytesBuilder(copy: false);
      await for (final chunk in response.stream) {
        data.add(chunk);
        if (data.length > length) {
          throw const FormatException('Oversized ASR runtime');
        }
        progress?.call(data.length);
      }
      if (data.length != length) {
        throw const FormatException('Incomplete ASR runtime');
      }
      final bytes = TransferableTypedData.fromList([data.takeBytes()]);
      await dir.parent.create(recursive: true);
      final stage = await dir.parent.createTemp('install-');
      try {
        await Isolate.run(() => _unpack(bytes, digest, stage.path));
        final staged = p.join(stage.path, p.basename(binary.path));
        if (!await File(staged).exists()) {
          throw const FormatException('Missing speech server');
        }
        if (!Platform.isWindows) {
          final result = await Process.run('/bin/chmod', ['755', staged]);
          if (result.exitCode != 0) {
            throw FileSystemException('Cannot enable speech server', staged);
          }
        }
        // A second window may have completed the same verified install.
        try {
          await stage.rename(dir.path);
        } on FileSystemException {
          if (!await binary.exists()) rethrow;
        }
      } finally {
        if (await stage.exists()) await stage.delete(recursive: true);
      }
      return binary.path;
    } finally {
      if (client == null) downloader.close();
    }
  }

  static void _unpack(TransferableTypedData data, String digest, String dir) {
    final bytes = data.materialize().asUint8List();
    if (sha256.convert(bytes).toString() != digest) {
      throw const FormatException('ASR runtime checksum mismatch');
    }
    final archive = Platform.isWindows
        ? ZipDecoder().decodeBytes(bytes)
        : TarDecoder().decodeBytes(GZipDecoder().decodeBytes(bytes));
    // Only the server and its libraries. Resolve archive links by basename
    // inside this fresh staging directory, never follow a filesystem path.
    final links = <String, String>{};
    for (final entry in archive) {
      final file = p.posix.basename(entry.name);
      if (!RegExp(r'^[a-zA-Z0-9_-][a-zA-Z0-9_.-]*$').hasMatch(file)) continue;
      if (!(file == 'llama-server' ||
          file == 'llama-server.exe' ||
          file.startsWith('LICENSE') ||
          (file.endsWith('.dll') ||
                  file.contains('.so') ||
                  file.endsWith('.dylib')) &&
              (!file.contains('-impl') || file.contains('server-impl')))) {
        continue;
      }
      if (entry.isSymbolicLink) {
        links[file] = p.posix.basename(entry.symbolicLink!);
      } else if (entry.isFile) {
        File(p.join(dir, file)).writeAsBytesSync(entry.content);
      }
    }
    for (final entry in links.entries) {
      if (entry.value == '.' ||
          entry.value == '..' ||
          !RegExp(r'^[a-zA-Z0-9_-][a-zA-Z0-9_.-]*$').hasMatch(entry.value)) {
        throw const FormatException('Invalid library link');
      }
      Link(p.join(dir, entry.key)).createSync(entry.value);
    }
  }
}
