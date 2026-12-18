/// Wire format shared by the PC Link server (desktop) and client (Quest,
/// Android). See docs/features/13-meta-quest.md, "PC files over USB".
library;

/// Port the headset connects to. Over USB, `adb reverse` maps this port on
/// the device to the server's ephemeral loopback port on the PC.
const int pcLinkDevicePort = 38765;

/// Path prefix of every endpoint, versioned so a newer server can keep
/// answering older clients.
const String pcLinkApiPrefix = '/cbpc/v1';

/// Protocol version reported by `/info`.
const int pcLinkProtocolVersion = 1;

/// `app` value in `/info`: tells a PC Link server apart from any other HTTP
/// server that happens to listen on the same port.
const String pcLinkAppId = 'cbfilehub';

/// Query parameter carrying the PIN, for players that cannot send headers.
const String pcLinkKeyParam = 'k';

/// UDP port a PC sharing over Wi‑Fi answers discovery broadcasts on.
const int pcLinkDiscoveryPort = 38766;

/// Payload of a discovery broadcast. A PC answers with [PcLinkInfo.toJson]
/// plus `port`, its Wi‑Fi server port.
const String pcLinkDiscoveryRequest = 'CBPC-DISCOVER/1';

/// `GET /info`: who is answering. Needs no PIN.
class PcLinkInfo {
  const PcLinkInfo({
    required this.id,
    required this.name,
    this.protocol = pcLinkProtocolVersion,
  });

  /// Stable per installation; the headset saves the PIN under it.
  final String id;

  /// Computer name, shown on the headset.
  final String name;
  final int protocol;

  Map<String, Object?> toJson() => {
    'app': pcLinkAppId,
    'protocol': protocol,
    'id': id,
    'name': name,
  };

  /// Null when [json] is not a PC Link server's answer.
  static PcLinkInfo? tryParse(Object? json) {
    if (json is! Map || json['app'] != pcLinkAppId) return null;
    final id = json['id'];
    final name = json['name'];
    final protocol = json['protocol'];
    if (id is! String || id.isEmpty || name is! String) return null;
    return PcLinkInfo(
      id: id,
      name: name,
      protocol: protocol is int ? protocol : pcLinkProtocolVersion,
    );
  }
}

/// A PC found on the local network, or through the USB tunnel.
class PcLinkEndpoint {
  const PcLinkEndpoint({
    required this.info,
    required this.host,
    required this.port,
  });

  final PcLinkInfo info;
  final String host;
  final int port;

  bool get isUsb => host == '127.0.0.1' && port == pcLinkDevicePort;
}

/// One row of `GET /list`.
class PcLinkEntry {
  const PcLinkEntry({
    required this.name,
    required this.isDirectory,
    this.size = -1,
    this.modified,
  });

  final String name;
  final bool isDirectory;

  /// Bytes; -1 for folders and unknown sizes.
  final int size;
  final DateTime? modified;

  Map<String, Object?> toJson() => {
    'name': name,
    'dir': isDirectory,
    'size': size,
    if (modified != null) 'mtime': modified!.millisecondsSinceEpoch,
  };

  static PcLinkEntry? tryParse(Object? json) {
    if (json is! Map) return null;
    final name = json['name'];
    if (name is! String || !isSafeSegment(name)) return null;
    final size = json['size'];
    final mtime = json['mtime'];
    return PcLinkEntry(
      name: name,
      isDirectory: json['dir'] == true,
      size: size is int ? size : -1,
      modified: mtime is int
          ? DateTime.fromMillisecondsSinceEpoch(mtime)
          : null,
    );
  }
}

/// A path segment that cannot climb out of, or re-root, a shared folder.
bool isSafeSegment(String segment) =>
    segment.isNotEmpty &&
    segment != '.' &&
    segment != '..' &&
    !segment.contains('/') &&
    !segment.contains(r'\') &&
    !segment.contains(':') &&
    !segment.contains('\u0000');

/// Splits a virtual path (`/Share/sub/file.mkv`) into safe segments, or
/// returns null when any segment is unsafe. `/` and the empty string are the
/// root and give no segments.
List<String>? splitVirtualPath(String path) {
  final segments = path.split('/').where((s) => s.isNotEmpty).toList();
  return segments.every(isSafeSegment) ? segments : null;
}
