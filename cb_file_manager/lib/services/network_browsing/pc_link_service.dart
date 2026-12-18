import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../pc_link/pc_link_protocol.dart';
import 'network_service_base.dart';

/// Size and date of a PC Link entry, keyed by its UI path.
class PcLinkMeta {
  const PcLinkMeta({required this.size, this.modified});

  /// Bytes; -1 for folders.
  final int size;
  final DateTime? modified;
}

/// Why a connect failed, for the headset UI.
enum PcLinkConnectFailure {
  unreachable,
  notPcLink,

  /// A different PC answers than the one the saved PIN belongs to.
  otherPc,
  wrongPin,
  locked,
}

/// A failed probe or request; [PcLinkService.connect] reports its
/// [failure] name as the error message.
class PcLinkException implements Exception {
  const PcLinkException(this.failure, [this.detail]);
  final PcLinkConnectFailure failure;
  final String? detail;

  @override
  String toString() =>
      'PcLinkException($failure${detail == null ? '' : ': $detail'})';
}

/// Browses the folders a PC running CB File Hub shares (Settings › PC Link).
///
/// Over USB the PC tunnels [pcLinkDevicePort] on this device to itself with
/// `adb reverse`, so the host is `127.0.0.1`. Read-only.
///
/// UI paths: `#network/PC/<host:port>/<share>/<sub/path>`.
class PcLinkService implements NetworkServiceBase {
  /// [available] overrides [isAvailable], for tests on desktop.
  PcLinkService({this._available});

  static const String scheme = 'pc';

  final bool? _available;

  String _host = '';
  int _port = pcLinkDevicePort;
  String _pin = '';
  bool _connected = false;
  PcLinkInfo? _info;
  HttpClient? _client;
  final Map<String, PcLinkMeta> _meta = {};

  PcLinkInfo? get info => _info;

  @override
  String get serviceName => 'PC';

  @override
  String get serviceDescription => 'CB File Hub on a computer';

  @override
  dynamic get serviceIcon => PhosphorIconsLight.desktopTower;

  /// Offered on Android (Quest and phones): the PC side is the desktop app.
  @override
  bool isAvailable() => _available ?? Platform.isAndroid;

  @override
  bool get isConnected => _connected;

  @override
  String get basePath => '$scheme://$_host:$_port';

  String get _uiRoot => '#network/PC/${Uri.encodeComponent('$_host:$_port')}';

  /// `GET /info` without a PIN. Throws [PcLinkException].
  static Future<PcLinkInfo> probe({
    String host = '127.0.0.1',
    int port = pcLinkDevicePort,
    Duration timeout = const Duration(seconds: 2),
  }) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await client
          .getUrl(
            Uri(
              scheme: 'http',
              host: host,
              port: port,
              path: '$pcLinkApiPrefix/info',
            ),
          )
          .timeout(timeout);
      final response = await request.close().timeout(timeout);
      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(timeout);
      if (response.statusCode != HttpStatus.ok) {
        throw const PcLinkException(PcLinkConnectFailure.notPcLink);
      }
      final info = PcLinkInfo.tryParse(_decode(body));
      if (info == null) {
        throw const PcLinkException(PcLinkConnectFailure.notPcLink);
      }
      return info;
    } on PcLinkException {
      rethrow;
    } catch (error) {
      throw PcLinkException(PcLinkConnectFailure.unreachable, '$error');
    } finally {
      client.close(force: true);
    }
  }

  /// [host] may carry the port (`127.0.0.1:38765`). [password] is the PIN.
  @override
  Future<ConnectionResult> connect({
    required String host,
    required String username,
    String? password,
    int? port,
    Map<String, dynamic>? additionalOptions,
  }) async {
    await disconnect();
    final authority = Uri.tryParse('pc://$host');
    _host = (authority?.host.isNotEmpty ?? false) ? authority!.host : host;
    _port =
        port ??
        ((authority?.hasPort ?? false) ? authority!.port : pcLinkDevicePort);
    _pin = password ?? '';
    try {
      final info = _info = await probe(host: _host, port: _port);
      // [username] is the server id the PIN was saved under. Every USB PC is
      // 127.0.0.1, so without this a tab restored with another PC plugged in
      // would send it the wrong PIN and use up its lockout attempts.
      if (username.isNotEmpty && username != info.id) {
        throw const PcLinkException(PcLinkConnectFailure.otherPc);
      }
      _client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
      // Checks the PIN.
      await _getJson('list', {'path': '/'});
      _connected = true;
      return ConnectionResult(success: true, connectedPath: basePath);
    } on PcLinkException catch (error) {
      await disconnect();
      return ConnectionResult(success: false, errorMessage: error.failure.name);
    } catch (error) {
      await disconnect();
      return ConnectionResult(success: false, errorMessage: '$error');
    }
  }

  @override
  Future<void> disconnect() async {
    _connected = false;
    _client?.close(force: true);
    _client = null;
    _meta.clear();
  }

  /// Virtual path (`/Share/sub`) of a UI path, or of a virtual path as is.
  String virtualPath(String path) {
    if (!path.startsWith('#network/')) {
      return path.startsWith('/') ? path : '/$path';
    }
    final parts = path.split('/');
    // '#network', 'PC', '<authority>', ...rest
    if (parts.length <= 3) return '/';
    final rest = parts.sublist(3).where((s) => s.isNotEmpty);
    return '/${rest.join('/')}';
  }

  PcLinkMeta? getMeta(String uiPath) => _meta[_trimSlash(uiPath)];

  @override
  Future<List<FileSystemEntity>> listDirectory(String path) async {
    if (!_connected) throw Exception('Not connected to PC');
    final dirPath = virtualPath(path);
    final json = await _getJson('list', {'path': dirPath});
    final raw = json is Map ? json['entries'] : null;
    final base = dirPath == '/' ? _uiRoot : '$_uiRoot$dirPath';
    final directories = <FileSystemEntity>[];
    final files = <FileSystemEntity>[];
    if (raw is List) {
      for (final item in raw) {
        final entry = PcLinkEntry.tryParse(item);
        if (entry == null) continue;
        final uiPath = '$base/${entry.name}';
        _meta[uiPath] = PcLinkMeta(
          size: entry.isDirectory ? -1 : entry.size,
          modified: entry.modified,
        );
        if (entry.isDirectory) {
          directories.add(Directory(uiPath));
        } else {
          files.add(File(uiPath));
        }
      }
    }
    return [...directories, ...files];
  }

  /// URL a player or image viewer can open directly; carries the PIN.
  Uri streamUrl(String path) {
    final segments = splitVirtualPath(virtualPath(path)) ?? const [];
    return Uri(
      scheme: 'http',
      host: _host,
      port: _port,
      pathSegments: [
        ...pcLinkApiPrefix.substring(1).split('/'),
        'file',
        ...segments,
      ],
      queryParameters: {pcLinkKeyParam: _pin},
    );
  }

  @override
  Future<File> getFile(String remotePath, String localPath) =>
      getFileWithProgress(remotePath, localPath, null);

  @override
  Future<File> getFileWithProgress(
    String remotePath,
    String localPath,
    void Function(double progress)? onProgress,
  ) async {
    final response = await _open(remotePath);
    final total = response.contentLength;
    final file = File(localPath);
    await file.parent.create(recursive: true);
    final sink = file.openWrite();
    var received = 0;
    try {
      await for (final chunk in response) {
        sink.add(chunk);
        received += chunk.length;
        if (onProgress != null) {
          onProgress(total > 0 ? received / total : -1);
        }
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
    onProgress?.call(1);
    return file;
  }

  @override
  Stream<List<int>>? openFileStream(String remotePath) {
    if (!_connected) return null;
    final controller = StreamController<List<int>>();
    () async {
      try {
        await controller.addStream(await _open(remotePath));
      } catch (error, stack) {
        controller.addError(error, stack);
      } finally {
        await controller.close();
      }
    }();
    return controller.stream;
  }

  @override
  Future<int?> getFileSize(String remotePath) async {
    final meta = getMeta(remotePath);
    if (meta != null && meta.size >= 0) return meta.size;
    final client = _client;
    if (client == null) return null;
    final request = await client.openUrl('HEAD', streamUrl(remotePath));
    final response = await request.close();
    await response.drain<void>();
    return response.statusCode == HttpStatus.ok && response.contentLength >= 0
        ? response.contentLength
        : null;
  }

  @override
  Future<Uint8List?> readFileData(String remotePath) async {
    final response = await _open(remotePath);
    final builder = BytesBuilder(copy: false);
    await for (final chunk in response) {
      builder.add(chunk);
    }
    return builder.takeBytes();
  }

  @override
  Future<Uint8List?> getThumbnail(String remotePath, int size) async => null;

  // Read-only in this version: the PC shares folders for viewing and copying
  // to the headset.
  @override
  Future<bool> putFile(String localPath, String remotePath) async => false;

  @override
  Future<bool> putFileWithProgress(
    String localPath,
    String remotePath,
    void Function(double progress)? onProgress,
  ) async => false;

  @override
  Future<bool> deleteFile(String path) async => false;

  @override
  Future<bool> createDirectory(String path) async => false;

  @override
  Future<bool> deleteDirectory(String path) async => false;

  @override
  Future<bool> rename(String oldPath, String newPath) async => false;

  Future<HttpClientResponse> _open(String remotePath) async {
    final client = _client;
    if (client == null) throw Exception('Not connected to PC');
    final request = await client.getUrl(streamUrl(remotePath));
    final response = await request.close();
    if (response.statusCode != HttpStatus.ok) {
      await response.drain<void>();
      throw _failure(response.statusCode);
    }
    return response;
  }

  Future<Object?> _getJson(String endpoint, Map<String, String> query) async {
    final client = _client;
    if (client == null) throw Exception('Not connected to PC');
    final request = await client.getUrl(
      Uri(
        scheme: 'http',
        host: _host,
        port: _port,
        path: '$pcLinkApiPrefix/$endpoint',
        queryParameters: query,
      ),
    );
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $_pin');
    final response = await request.close();
    final body = await response.transform(utf8.decoder).join();
    if (response.statusCode != HttpStatus.ok) {
      throw _failure(response.statusCode, body);
    }
    return _decode(body);
  }

  static Exception _failure(int status, [String? body]) => switch (status) {
    HttpStatus.unauthorized => const PcLinkException(
      PcLinkConnectFailure.wrongPin,
    ),
    HttpStatus.tooManyRequests => const PcLinkException(
      PcLinkConnectFailure.locked,
    ),
    _ => HttpException(
      'PC Link: HTTP $status${body == null || body.isEmpty ? '' : ' $body'}',
    ),
  };

  static Object? _decode(String body) {
    try {
      return jsonDecode(body);
    } on FormatException {
      return null;
    }
  }

  static String _trimSlash(String path) => path.length > 1 && path.endsWith('/')
      ? path.substring(0, path.length - 1)
      : path;
}
