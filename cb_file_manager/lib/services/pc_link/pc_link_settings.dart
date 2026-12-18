import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

/// What the PC shares with a headset, kept in `pc_link.json` in the app
/// support folder.
class PcLinkSettings {
  const PcLinkSettings({
    required this.enabled,
    this.lan = false,
    required this.serverId,
    required this.pin,
    required this.folders,
  });

  final bool enabled;

  /// Also share on the local network (Wi‑Fi), with discovery.
  final bool lan;

  /// Stable per installation; the headset saves the PIN under it.
  final String serverId;

  /// Six digits. Every request except `/info` must carry it.
  final String pin;

  /// Absolute paths of the shared folders, in the order the user added them.
  final List<String> folders;

  static PcLinkSettings fresh() => PcLinkSettings(
    enabled: false,
    serverId: const Uuid().v4(),
    pin: newPin(),
    folders: const [],
  );

  static String newPin([Random? random]) {
    final rng = random ?? Random.secure();
    return List.generate(6, (_) => rng.nextInt(10)).join();
  }

  PcLinkSettings copyWith({
    bool? enabled,
    bool? lan,
    String? pin,
    List<String>? folders,
  }) => PcLinkSettings(
    enabled: enabled ?? this.enabled,
    lan: lan ?? this.lan,
    serverId: serverId,
    pin: pin ?? this.pin,
    folders: List.unmodifiable(folders ?? this.folders),
  );

  Map<String, Object?> toJson() => {
    'enabled': enabled,
    'lan': lan,
    'serverId': serverId,
    'pin': pin,
    'folders': folders,
  };

  /// Missing or malformed fields fall back to fresh values, so a damaged
  /// file never blocks the feature.
  static PcLinkSettings fromJson(Object? json) {
    final defaults = fresh();
    if (json is! Map) return defaults;
    final serverId = json['serverId'];
    final pin = json['pin'];
    final folders = json['folders'];
    return PcLinkSettings(
      enabled: json['enabled'] == true,
      lan: json['lan'] == true,
      serverId: serverId is String && serverId.isNotEmpty
          ? serverId
          : defaults.serverId,
      pin: pin is String && RegExp(r'^\d{6}$').hasMatch(pin)
          ? pin
          : defaults.pin,
      folders: List.unmodifiable(
        folders is List ? folders.whereType<String>() : const <String>[],
      ),
    );
  }
}

/// Loads and saves [PcLinkSettings].
class PcLinkSettingsStore {
  PcLinkSettingsStore({Future<Directory> Function()? directory})
    : _directory = directory ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _directory;

  Future<File> _file() async =>
      File(p.join((await _directory()).path, 'pc_link.json'));

  Future<PcLinkSettings> load() async {
    final file = await _file();
    try {
      if (await file.exists()) {
        return PcLinkSettings.fromJson(jsonDecode(await file.readAsString()));
      }
    } on FormatException {
      // Rewritten below with fresh values.
    } on FileSystemException {
      // Same.
    }
    final settings = PcLinkSettings.fresh();
    await save(settings);
    return settings;
  }

  Future<void> save(PcLinkSettings settings) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(jsonEncode(settings.toJson()), flush: true);
    await temp.rename(file.path);
  }
}
