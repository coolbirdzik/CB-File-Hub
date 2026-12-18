import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'pc_link_protocol.dart';

/// PC side: answers discovery broadcasts from headsets on the local network
/// with the PC's identity and Wi‑Fi server port.
class PcLinkDiscoveryResponder {
  PcLinkDiscoveryResponder({
    required this._info,
    required this._serverPort,
    this._udpPort = pcLinkDiscoveryPort,
  });

  final PcLinkInfo Function() _info;
  final int? Function() _serverPort;
  final int _udpPort;
  RawDatagramSocket? _socket;

  /// The bound UDP port (differs from the requested one only when it was 0).
  int? get port => _socket?.port;

  Future<void> start() async {
    if (_socket != null) return;
    final socket = await RawDatagramSocket.bind(
      InternetAddress.anyIPv4,
      _udpPort,
      reuseAddress: true,
    );
    _socket = socket;
    socket.listen((event) {
      if (event != RawSocketEvent.read) return;
      final datagram = socket.receive();
      if (datagram == null) return;
      final String text;
      try {
        text = utf8.decode(datagram.data);
      } on FormatException {
        return;
      }
      final serverPort = _serverPort();
      if (text.trim() != pcLinkDiscoveryRequest || serverPort == null) return;
      final reply = utf8.encode(
        jsonEncode({..._info().toJson(), 'port': serverPort}),
      );
      socket.send(reply, datagram.address, datagram.port);
    });
  }

  void stop() {
    _socket?.close();
    _socket = null;
  }
}

/// Headset side: broadcasts a discovery request and collects the PCs that
/// answer within [timeout]. [targets] defaults to the limited broadcast
/// address plus each IPv4 interface's /24 broadcast address.
Future<List<PcLinkEndpoint>> discoverPcLinkHosts({
  Duration timeout = const Duration(milliseconds: 1500),
  int udpPort = pcLinkDiscoveryPort,
  List<InternetAddress>? targets,
}) async {
  final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
  socket.broadcastEnabled = true;
  final found = <String, PcLinkEndpoint>{};
  final subscription = socket.listen((event) {
    if (event != RawSocketEvent.read) return;
    final datagram = socket.receive();
    if (datagram == null) return;
    try {
      final json = jsonDecode(utf8.decode(datagram.data));
      final info = PcLinkInfo.tryParse(json);
      final port = json is Map ? json['port'] : null;
      if (info == null || port is! int || port <= 0 || port > 65535) return;
      found.putIfAbsent(
        info.id,
        () => PcLinkEndpoint(
          info: info,
          host: datagram.address.address,
          port: port,
        ),
      );
    } on FormatException {
      // Not a PC Link answer.
    }
  });
  try {
    final addresses = targets ?? await _broadcastTargets();
    final request = utf8.encode(pcLinkDiscoveryRequest);
    // Twice: Wi‑Fi drops the odd broadcast.
    for (var round = 0; round < 2; round++) {
      for (final address in addresses) {
        try {
          socket.send(request, address, udpPort);
        } on SocketException {
          // An interface without a route to that address.
        }
      }
      await Future<void>.delayed(timeout ~/ 3);
    }
    await Future<void>.delayed(timeout - (timeout ~/ 3) * 2);
  } finally {
    await subscription.cancel();
    socket.close();
  }
  return found.values.toList();
}

Future<List<InternetAddress>> _broadcastTargets() async {
  final targets = <InternetAddress>[InternetAddress('255.255.255.255')];
  try {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
    );
    for (final interface in interfaces) {
      for (final address in interface.addresses) {
        if (address.isLoopback || address.isLinkLocal) continue;
        final parts = address.address.split('.');
        if (parts.length != 4) continue;
        targets.add(InternetAddress('${parts.take(3).join('.')}.255'));
      }
    }
  } on SocketException {
    // Fall back to the limited broadcast alone.
  }
  return targets;
}

/// IPv4 addresses of this machine on its local networks, for Settings.
Future<List<String>> localIpv4Addresses() async {
  try {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
    );
    return [
      for (final interface in interfaces)
        for (final address in interface.addresses)
          if (!address.isLoopback && !address.isLinkLocal) address.address,
    ];
  } on SocketException {
    return const [];
  }
}
