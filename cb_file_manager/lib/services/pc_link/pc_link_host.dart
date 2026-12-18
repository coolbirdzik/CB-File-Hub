import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'adb_reverse_manager.dart';
import 'pc_link_discovery.dart';
import 'pc_link_protocol.dart';
import 'pc_link_server.dart';
import 'pc_link_settings.dart';

/// Desktop side of PC Link: runs the file server while sharing is on and
/// keeps every USB-connected headset tunnelled to it. With Wi‑Fi sharing on,
/// a second server listens on the local network and answers discovery.
///
/// Runs in the main window's process only (see `main.dart`).
class PcLinkHost extends ChangeNotifier {
  PcLinkHost({
    PcLinkSettingsStore? store,
    this._useAdb = true,
    this._lanPort = pcLinkDevicePort,
    this._discoveryPort = pcLinkDiscoveryPort,
  }) : _store = store ?? PcLinkSettingsStore();

  static final PcLinkHost instance = PcLinkHost();

  static bool get supported =>
      Platform.isWindows || Platform.isLinux || Platform.isMacOS;

  final PcLinkSettingsStore _store;
  final bool _useAdb;
  final int _lanPort;
  final int _discoveryPort;

  PcLinkSettings? _settings;
  List<PcLinkShare> _shares = const [];
  PcLinkServer? _server;
  AdbReverseManager? _adb;
  PcLinkServer? _lanServer;
  PcLinkDiscoveryResponder? _responder;
  List<String> _lanAddresses = const [];
  String? _lanError;
  Future<void>? _loading;
  String? _error;

  PcLinkSettings? get settings => _settings;
  List<PcLinkShare> get shares => _shares;
  bool get isRunning => _server?.isRunning ?? false;
  int? get port => _server?.port;
  String? get error => _error;
  AdbLinkStatus get adbStatus => _adb?.status.value ?? const AdbLinkStatus();

  /// Wi‑Fi server port while Wi‑Fi sharing runs.
  int? get lanPort => _lanServer?.port;

  /// This PC's local-network addresses, shown in Settings.
  List<String> get lanAddresses => _lanAddresses;
  String? get lanError => _lanError;

  /// A failed load is not cached: the next call tries again.
  Future<void> _ensureLoaded() => _loading ??= () async {
    try {
      _apply(await _store.load());
    } catch (_) {
      _loading = null;
      rethrow;
    }
  }();

  /// Called at startup: starts sharing when the user left it on.
  Future<void> startIfEnabled() async {
    try {
      await _ensureLoaded();
      if (_settings!.enabled) await _start();
    } catch (error) {
      _error = '$error';
      notifyListeners();
    }
  }

  /// Loads the settings for the Settings screen without starting anything.
  /// A failure is reported through [error], not thrown.
  Future<void> load() async {
    try {
      await _ensureLoaded();
    } catch (error) {
      _error = '$error';
    }
    notifyListeners();
  }

  Future<void> setEnabled(bool enabled) async {
    await _update((s) => s.copyWith(enabled: enabled));
    if (enabled) {
      await _start();
    } else {
      await _stop();
    }
  }

  Future<void> setLan(bool lan) async {
    await _update((s) => s.copyWith(lan: lan));
    if (lan && _server != null) {
      await _startLan();
    } else if (!lan) {
      await _stopLan();
    }
    notifyListeners();
  }

  Future<void> addFolder(String path) => _update((s) {
    final exists = s.folders.any((f) => _samePath(f, path));
    return exists ? s : s.copyWith(folders: [...s.folders, path]);
  });

  Future<void> removeFolder(String path) => _update(
    (s) => s.copyWith(
      folders: s.folders.where((f) => !_samePath(f, path)).toList(),
    ),
  );

  /// A new PIN; headsets that saved the old one are asked again.
  Future<void> regeneratePin() =>
      _update((s) => s.copyWith(pin: PcLinkSettings.newPin()));

  /// Re-checks connected devices now instead of at the next poll.
  Future<void> refreshDevices() async {
    await _adb?.poll();
    if (_lanServer != null) {
      _lanAddresses = await localIpv4Addresses();
      notifyListeners();
    }
  }

  Future<void> _update(PcLinkSettings Function(PcLinkSettings) change) async {
    await _ensureLoaded();
    final next = change(_settings!);
    if (identical(next, _settings)) return;
    _apply(next);
    notifyListeners();
    await _store.save(next);
  }

  void _apply(PcLinkSettings settings) {
    _settings = settings;
    _shares = PcLinkShare.withUniqueNames(settings.folders);
  }

  Future<void> _start() async {
    if (_server != null) return;
    _error = null;
    final server = _newServer(InternetAddress.loopbackIPv4, 0);
    try {
      final port = await server.start();
      _server = server;
      if (_settings!.lan) await _startLan();
      if (_useAdb) {
        final adb = AdbReverseManager(
          devicePort: pcLinkDevicePort,
          hostPort: port,
        )..status.addListener(notifyListeners);
        _adb = adb;
        notifyListeners();
        await adb.start();
      }
    } catch (error) {
      _error = '$error';
      await _stop();
    }
    notifyListeners();
  }

  PcLinkServer _newServer(InternetAddress address, int port) => PcLinkServer(
    info: _info,
    pin: () => _settings!.pin,
    shares: () => _shares,
    address: address,
    port: port,
  );

  PcLinkInfo _info() =>
      PcLinkInfo(id: _settings!.serverId, name: Platform.localHostname);

  Future<void> _startLan() async {
    if (_lanServer != null) return;
    _lanError = null;
    PcLinkServer? server;
    try {
      server = _newServer(InternetAddress.anyIPv4, _lanPort);
      try {
        await server.start();
      } on SocketException {
        // The usual port is taken (another copy of the app?): any port works,
        // discovery tells headsets which one.
        server = _newServer(InternetAddress.anyIPv4, 0);
        await server.start();
      }
      final responder = PcLinkDiscoveryResponder(
        info: _info,
        serverPort: () => _lanServer?.port,
        udpPort: _discoveryPort,
      );
      _lanServer = server;
      await responder.start();
      _responder = responder;
      _lanAddresses = await localIpv4Addresses();
    } catch (error) {
      _lanError = '$error';
      await _stopLan();
    }
    notifyListeners();
  }

  Future<void> _stopLan() async {
    final server = _lanServer;
    _lanServer = null;
    _responder?.stop();
    _responder = null;
    _lanAddresses = const [];
    await server?.stop();
  }

  Future<void> _stop() async {
    await _stopLan();
    final adb = _adb;
    final server = _server;
    _adb = null;
    _server = null;
    if (adb != null) {
      adb.status.removeListener(notifyListeners);
      await adb.stop();
      adb.dispose();
    }
    await server?.stop();
    notifyListeners();
  }

  static bool _samePath(String a, String b) =>
      Platform.isWindows ? a.toLowerCase() == b.toLowerCase() : a == b;
}
