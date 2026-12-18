import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:mime/mime.dart';
import 'package:path/path.dart' as p;
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;

import 'pc_link_protocol.dart';

/// A folder the PC shares, shown on the headset as a top-level folder.
class PcLinkShare {
  const PcLinkShare({required this.name, required this.path});

  /// Unique among the shares; see [PcLinkShare.withUniqueNames].
  final String name;
  final String path;

  /// Names the shares after their folders, adding " (2)", " (3)" to repeats
  /// and replacing characters a path segment cannot hold.
  static List<PcLinkShare> withUniqueNames(Iterable<String> paths) {
    final used = <String>{};
    final shares = <PcLinkShare>[];
    for (final path in paths) {
      var base = p.basename(p.normalize(path));
      if (base.isEmpty || base == p.separator) base = path;
      base = base.replaceAll(RegExp(r'[\\/:\u0000]'), '').trim();
      if (!isSafeSegment(base)) base = 'Folder';
      var name = base;
      for (var n = 2; !used.add(name.toLowerCase()); n++) {
        name = '$base ($n)';
      }
      shares.add(PcLinkShare(name: name, path: path));
    }
    return shares;
  }
}

/// Read-only file server for the headset. Serves only [shares], and only to
/// requests carrying the PIN.
///
/// Over USB it listens on loopback and `adb reverse` carries the headset's
/// connections to it, so nothing is exposed to the network.
class PcLinkServer {
  PcLinkServer({
    required this._info,
    required this._pin,
    required this._shares,
    InternetAddress? address,
    int port = 0,
    DateTime Function()? clock,
  }) : _address = address ?? InternetAddress.loopbackIPv4,
       _requestedPort = port,
       _clock = clock ?? DateTime.now;

  final PcLinkInfo Function() _info;
  final String Function() _pin;
  final List<PcLinkShare> Function() _shares;
  final InternetAddress _address;
  final int _requestedPort;
  final DateTime Function() _clock;

  HttpServer? _server;

  /// Wrong PINs in a row; [maxFailedAttempts] of them lock the server for
  /// [lockout], so another app on the headset cannot try every PIN.
  int _failedAttempts = 0;
  DateTime? _lockedUntil;

  static const int maxFailedAttempts = 10;
  static const Duration lockout = Duration(seconds: 30);

  int? get port => _server?.port;
  bool get isRunning => _server != null;

  Future<int> start() async {
    final running = _server;
    if (running != null) return running.port;
    final server = await shelf_io.serve(
      _handle,
      _address,
      _requestedPort,
      shared: false,
    );
    server.autoCompress = false;
    server.idleTimeout = const Duration(seconds: 30);
    _server = server;
    return server.port;
  }

  Future<void> stop() async {
    final server = _server;
    _server = null;
    await server?.close(force: true);
  }

  Future<Response> _handle(Request request) async {
    final segments = request.url.pathSegments;
    final prefix = pcLinkApiPrefix.substring(1).split('/');
    if (segments.length <= prefix.length ||
        !_startsWith(segments, prefix) ||
        (request.method != 'GET' && request.method != 'HEAD')) {
      return Response.notFound('Not found');
    }
    final endpoint = segments[prefix.length];
    final rest = segments.sublist(prefix.length + 1);

    if (endpoint == 'info' && rest.isEmpty) {
      return _json(_info().toJson());
    }

    final denied = _authorize(request);
    if (denied != null) return denied;

    try {
      return switch (endpoint) {
        'list' when rest.isEmpty => await _list(
          request.url.queryParameters['path'] ?? '/',
        ),
        'file' => await _file(request, rest),
        _ => Response.notFound('Not found'),
      };
    } on FileSystemException catch (error) {
      return Response.forbidden(error.osError?.message ?? error.message);
    }
  }

  Response? _authorize(Request request) {
    final now = _clock();
    final lockedUntil = _lockedUntil;
    if (lockedUntil != null && now.isBefore(lockedUntil)) {
      return Response(429, body: 'Too many wrong PINs; try again shortly');
    }
    final header = request.headers['authorization'];
    final given = header != null && header.startsWith('Bearer ')
        ? header.substring('Bearer '.length).trim()
        : request.url.queryParameters[pcLinkKeyParam];
    final pin = _pin();
    if (pin.isNotEmpty && given == pin) {
      _failedAttempts = 0;
      _lockedUntil = null;
      return null;
    }
    if (++_failedAttempts >= maxFailedAttempts) {
      _failedAttempts = 0;
      _lockedUntil = now.add(lockout);
    }
    return Response(401, body: 'Wrong PIN');
  }

  Future<Response> _list(String virtualPath) async {
    final segments = splitVirtualPath(virtualPath);
    if (segments == null) return Response.forbidden('Invalid path');
    if (segments.isEmpty) {
      final entries = <Map<String, Object?>>[];
      for (final share in _shares()) {
        final stat = await FileStat.stat(share.path);
        if (stat.type == FileSystemEntityType.notFound) continue;
        entries.add(
          PcLinkEntry(
            name: share.name,
            isDirectory: true,
            modified: stat.modified,
          ).toJson(),
        );
      }
      return _json({'entries': entries});
    }

    final dirPath = _resolve(segments);
    if (dirPath == null) return Response.notFound('Not found');
    final dir = Directory(dirPath);
    if (!await dir.exists()) return Response.notFound('Not found');

    final entries = <Map<String, Object?>>[];
    await for (final entity in dir.list(followLinks: true)) {
      final name = p.basename(entity.path);
      if (_hiddenSystemName(name)) continue;
      try {
        final stat = await entity.stat();
        final isDirectory = stat.type == FileSystemEntityType.directory;
        if (!isDirectory && stat.type != FileSystemEntityType.file) continue;
        entries.add(
          PcLinkEntry(
            name: name,
            isDirectory: isDirectory,
            size: isDirectory ? -1 : stat.size,
            modified: stat.modified,
          ).toJson(),
        );
      } on FileSystemException {
        // Locked or vanished while listing: leave it out.
      }
    }
    return _json({'entries': entries});
  }

  Future<Response> _file(Request request, List<String> segments) async {
    if (segments.length < 2 || !segments.every(isSafeSegment)) {
      return Response.notFound('Not found');
    }
    final filePath = _resolve(segments);
    if (filePath == null) return Response.notFound('Not found');
    final file = File(filePath);
    if (!await file.exists()) return Response.notFound('Not found');

    final size = await file.length();
    final headers = <String, String>{
      HttpHeaders.acceptRangesHeader: 'bytes',
      HttpHeaders.contentTypeHeader:
          lookupMimeType(filePath) ?? 'application/octet-stream',
      HttpHeaders.cacheControlHeader: 'no-store',
    };

    final range = parseByteRange(request.headers['range'], size);
    if (range == _invalidRange) {
      return Response(
        HttpStatus.requestedRangeNotSatisfiable,
        headers: {HttpHeaders.contentRangeHeader: 'bytes */$size'},
      );
    }
    final (start, end) = range ?? (0, size - 1);
    final length = size == 0 ? 0 : end - start + 1;
    headers[HttpHeaders.contentLengthHeader] = '$length';
    if (range != null) {
      headers[HttpHeaders.contentRangeHeader] = 'bytes $start-$end/$size';
    }
    final status = range != null ? HttpStatus.partialContent : HttpStatus.ok;
    if (request.method == 'HEAD' || length == 0) {
      return Response(status, headers: headers);
    }
    return Response(
      status,
      body: file.openRead(start, end + 1),
      headers: headers,
    );
  }

  /// Absolute path of [segments] (share name first) inside its share, or
  /// null when the share does not exist or the path would leave it.
  String? _resolve(List<String> segments) {
    PcLinkShare? share;
    for (final candidate in _shares()) {
      if (candidate.name.toLowerCase() == segments.first.toLowerCase()) {
        share = candidate;
        break;
      }
    }
    if (share == null) return null;
    final root = p.normalize(p.absolute(share.path));
    final full = p.normalize(p.joinAll([root, ...segments.skip(1)]));
    if (full != root && !p.isWithin(root, full)) return null;
    return full;
  }

  static bool _hiddenSystemName(String name) =>
      name.startsWith(r'$') ||
      name == 'System Volume Information' ||
      name == 'desktop.ini' ||
      name == 'Thumbs.db';

  static bool _startsWith(List<String> list, List<String> prefix) {
    for (var i = 0; i < prefix.length; i++) {
      if (list[i] != prefix[i]) return false;
    }
    return true;
  }

  static Response _json(Object value) => Response.ok(
    jsonEncode(value),
    headers: {
      HttpHeaders.contentTypeHeader: 'application/json; charset=utf-8',
      HttpHeaders.cacheControlHeader: 'no-store',
    },
  );
}

const (int, int) _invalidRange = (-1, -1);

/// Parses a single `bytes=` range against a file of [size] bytes. Returns
/// null for no (or an ignorable) Range header, `(-1, -1)` for an
/// unsatisfiable one, otherwise the inclusive `(start, end)`.
(int, int)? parseByteRange(String? header, int size) {
  if (header == null) return null;
  final match = RegExp(r'^bytes=(\d*)-(\d*)$').firstMatch(header.trim());
  // Multi-range and other units: serve the whole file, as RFC 9110 allows.
  if (match == null) return null;
  final first = match.group(1)!;
  final last = match.group(2)!;
  if (first.isEmpty && last.isEmpty) return null;
  if (size == 0) return _invalidRange;
  if (first.isEmpty) {
    final suffix = int.parse(last);
    if (suffix == 0) return _invalidRange;
    return (suffix >= size ? 0 : size - suffix, size - 1);
  }
  final start = int.parse(first);
  if (start >= size) return _invalidRange;
  final end = last.isEmpty ? size - 1 : int.parse(last);
  if (end < start) return _invalidRange;
  return (start, end >= size ? size - 1 : end);
}
