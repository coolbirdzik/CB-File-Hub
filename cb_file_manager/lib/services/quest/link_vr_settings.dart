import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../helpers/core/user_preferences.dart';
import 'quest_platform.dart';

/// Surroundings around the screens in VR mode: pure black ([none]) or a
/// real photo panorama (windows/vr_mode/panorama.cpp). Indices match
/// `Environment` in windows/vr_mode/layout.h: add new ones at the end.
/// Saved settings use the names, so keep them even where the picture has
/// changed ([space] is a starry night, [studio] a loft, [aurora] a snowy
/// lake).
enum LinkVrEnvironment {
  none,
  cinema,
  space,
  sunset,
  studio,
  aurora,
  city,
  beach,
  light,

  /// The real room, from the headset's cameras; black when the headset or
  /// its runtime cannot show it ([LinkVrPanel.passthroughAvailable]).
  passthrough,
}

/// How the two eye images of a 3D video are packed into a frame.
/// Indices match `VideoMode::stereo_size` in windows/vr_mode/layout.h.
enum LinkVrStereoSize {
  /// Guess from the frame: a very wide (or tall) frame is full size.
  auto,

  /// Each eye is squeezed to half the frame (the usual "half SBS").
  half,

  /// Each eye keeps its own aspect ratio ("full SBS").
  full,
}

/// Which screen a [LinkVrScreen] places: the app window or the video.
enum LinkVrScreenKind { panel, video }

/// Size and place of a screen in the headset, in metres. Limits match
/// windows/vr_mode/layout.h.
@immutable
class LinkVrScreen {
  const LinkVrScreen({
    required this.width,
    required this.distance,
    this.height = 0,
    this.curved = false,
  });

  static const double minWidth = 0.6;
  static const double maxWidth = 14;
  static const double minDistance = 0.6;
  static const double maxDistance = 12;
  static const double maxHeight = 3;

  static const panelDefault = LinkVrScreen(width: 2.6, distance: 1.5);

  /// The app window's default before 2026-12-13. Saved settings still at it
  /// were never changed, so they get the new, bigger default.
  static const oldPanelDefault = LinkVrScreen(width: 2.0, distance: 1.5);
  static const videoDefault = LinkVrScreen(width: 3.2, distance: 2.6);

  /// Width of the screen.
  final double width;

  /// Distance from the eyes (the radius when [curved]).
  final double distance;

  /// Centre height relative to the eyes.
  final double height;

  /// Bent around the viewer instead of flat.
  final bool curved;

  LinkVrScreen copyWith({
    double? width,
    double? distance,
    double? height,
    bool? curved,
  }) {
    return LinkVrScreen(
      width: width ?? this.width,
      distance: distance ?? this.distance,
      height: height ?? this.height,
      curved: curved ?? this.curved,
    ).clamped();
  }

  LinkVrScreen clamped() {
    return LinkVrScreen(
      width: width.clamp(minWidth, maxWidth).toDouble(),
      distance: distance.clamp(minDistance, maxDistance).toDouble(),
      height: height.clamp(-maxHeight, maxHeight).toDouble(),
      curved: curved,
    );
  }

  /// `screen <panel|video> <width> <distance> <height> <curved>`.
  String line(LinkVrScreenKind kind) => [
    'screen',
    kind.name,
    width.toStringAsFixed(3),
    distance.toStringAsFixed(3),
    height.toStringAsFixed(3),
    curved ? '1' : '0',
  ].join('\t');

  /// Reads a `screen` line from the VR process.
  static (LinkVrScreenKind, LinkVrScreen)? tryParse(List<String> fields) {
    if (fields.length < 6 || fields[0] != 'screen') return null;
    final kind = switch (fields[1]) {
      'panel' => LinkVrScreenKind.panel,
      'video' => LinkVrScreenKind.video,
      _ => null,
    };
    final width = double.tryParse(fields[2]);
    final distance = double.tryParse(fields[3]);
    final height = double.tryParse(fields[4]);
    if (kind == null || width == null || distance == null || height == null) {
      return null;
    }
    if (!(width > 0) || !(distance > 0)) return null;
    return (
      kind,
      LinkVrScreen(
        width: width,
        distance: distance,
        height: height,
        curved: fields[5] == '1',
      ).clamped(),
    );
  }

  Map<String, Object> toJson() => {
    'width': width,
    'distance': distance,
    'height': height,
    'curved': curved,
  };

  static LinkVrScreen fromJson(Object? json, LinkVrScreen fallback) {
    if (json is! Map) return fallback;
    double read(String key, double value) {
      final field = json[key];
      return field is num && field.isFinite ? field.toDouble() : value;
    }

    final curved = json['curved'];
    return LinkVrScreen(
      width: read('width', fallback.width),
      distance: read('distance', fallback.distance),
      height: read('height', fallback.height),
      curved: curved is bool ? curved : fallback.curved,
    ).clamped();
  }

  @override
  bool operator ==(Object other) =>
      other is LinkVrScreen &&
      other.width == width &&
      other.distance == distance &&
      other.height == height &&
      other.curved == curved;

  @override
  int get hashCode => Object.hash(width, distance, height, curved);
}

/// How the playing video is shown: its shape, 3D layout and frame aspect.
@immutable
class LinkVrVideoMode {
  const LinkVrVideoMode({
    this.projection = QuestVrProjection.flatScreen,
    this.stereo = QuestVrStereo.mono,
    this.swapEyes = false,
    this.aspect = 0,
    this.stereoSize = LinkVrStereoSize.auto,
  });

  factory LinkVrVideoMode.of(QuestVrLayout layout) =>
      LinkVrVideoMode(projection: layout.projection, stereo: layout.stereo);

  /// Aspect ratios offered for a flat screen; 0 keeps the video's own.
  static const aspects = <double>[0, 16 / 9, 4 / 3, 21 / 9, 2.35, 1];

  final QuestVrProjection projection;
  final QuestVrStereo stereo;

  /// Left and right images are the other way round.
  final bool swapEyes;

  /// Width / height of one eye's picture on a flat screen, 0 = the video's.
  final double aspect;
  final LinkVrStereoSize stereoSize;

  LinkVrVideoMode copyWith({
    QuestVrProjection? projection,
    QuestVrStereo? stereo,
    bool? swapEyes,
    double? aspect,
    LinkVrStereoSize? stereoSize,
  }) {
    return LinkVrVideoMode(
      projection: projection ?? this.projection,
      stereo: stereo ?? this.stereo,
      swapEyes: swapEyes ?? this.swapEyes,
      aspect: aspect ?? this.aspect,
      stereoSize: stereoSize ?? this.stereoSize,
    );
  }

  /// `mode <projection> <stereo> <swapEyes> <aspect> <stereoSize>`.
  String line() => [
    'mode',
    '${projection.index}',
    '${stereo.index}',
    swapEyes ? '1' : '0',
    aspect.toStringAsFixed(4),
    '${stereoSize.index}',
  ].join('\t');

  @override
  bool operator ==(Object other) =>
      other is LinkVrVideoMode &&
      other.projection == projection &&
      other.stereo == stereo &&
      other.swapEyes == swapEyes &&
      other.aspect == aspect &&
      other.stereoSize == stereoSize;

  @override
  int get hashCode =>
      Object.hash(projection, stereo, swapEyes, aspect, stereoSize);
}

/// Playback state the VR process reports about four times a second.
@immutable
class LinkVrVideoStatus {
  const LinkVrVideoStatus({
    required this.position,
    required this.duration,
    required this.paused,
    required this.projection,
    required this.stereo,
  });

  final Duration position;
  final Duration duration;
  final bool paused;
  final QuestVrProjection projection;
  final QuestVrStereo stereo;

  /// Reads `video <positionMs> <durationMs> <paused> <projection> <stereo>`.
  static LinkVrVideoStatus? tryParse(List<String> fields) {
    if (fields.length < 6 || fields[0] != 'video') return null;
    final position = int.tryParse(fields[1]);
    final duration = int.tryParse(fields[2]);
    final projection = int.tryParse(fields[4]);
    final stereo = int.tryParse(fields[5]);
    if (position == null ||
        duration == null ||
        projection == null ||
        stereo == null ||
        projection < 0 ||
        projection >= QuestVrProjection.values.length ||
        stereo < 0 ||
        stereo >= QuestVrStereo.values.length) {
      return null;
    }
    return LinkVrVideoStatus(
      position: Duration(milliseconds: position < 0 ? 0 : position),
      duration: Duration(milliseconds: duration < 0 ? 0 : duration),
      paused: fields[3] == '1',
      projection: QuestVrProjection.values[projection],
      stereo: QuestVrStereo.values[stereo],
    );
  }
}

/// What VR mode remembers between sessions.
@immutable
class LinkVrSettings {
  const LinkVrSettings({
    this.followCaptions = true,
    this.environment = LinkVrEnvironment.none,
    this.panel = LinkVrScreen.panelDefault,
    this.video = LinkVrScreen.videoDefault,
  });

  final LinkVrEnvironment environment;
  final bool followCaptions;
  final LinkVrScreen panel;
  final LinkVrScreen video;

  LinkVrScreen screen(LinkVrScreenKind kind) =>
      kind == LinkVrScreenKind.panel ? panel : video;

  LinkVrSettings copyWith({
    bool? followCaptions,
    LinkVrEnvironment? environment,
    LinkVrScreen? panel,
    LinkVrScreen? video,
  }) {
    return LinkVrSettings(
      followCaptions: followCaptions ?? this.followCaptions,
      environment: environment ?? this.environment,
      panel: panel ?? this.panel,
      video: video ?? this.video,
    );
  }

  LinkVrSettings withScreen(LinkVrScreenKind kind, LinkVrScreen screen) =>
      kind == LinkVrScreenKind.panel
      ? copyWith(panel: screen)
      : copyWith(video: screen);

  /// `env <environment>`.
  String environmentLine() => 'env\t${environment.index}';
  String captionFollowLine() => 'caption-follow\t${followCaptions ? 1 : 0}';

  /// The saved settings, or the defaults.
  static Future<LinkVrSettings> load() async {
    try {
      return decode(await UserPreferences.instance.getLinkVrSettingsJson());
    } catch (e) {
      debugPrint('LinkVrSettings: not loaded: $e');
      return const LinkVrSettings();
    }
  }

  String encode() => jsonEncode({
    'followCaptions': followCaptions,
    'environment': environment.name,
    'panel': panel.toJson(),
    'video': video.toJson(),
  });

  static LinkVrSettings decode(String? text) {
    if (text == null || text.isEmpty) return const LinkVrSettings();
    try {
      final json = jsonDecode(text);
      if (json is! Map) return const LinkVrSettings();
      final environment = LinkVrEnvironment.values.firstWhere(
        (value) => value.name == json['environment'],
        orElse: () => LinkVrEnvironment.none,
      );
      final panel = LinkVrScreen.fromJson(
        json['panel'],
        LinkVrScreen.panelDefault,
      );
      return LinkVrSettings(
        followCaptions: json['followCaptions'] != false,
        environment: environment,
        panel: panel == LinkVrScreen.oldPanelDefault
            ? LinkVrScreen.panelDefault
            : panel,
        video: LinkVrScreen.fromJson(json['video'], LinkVrScreen.videoDefault),
      );
    } on FormatException {
      return const LinkVrSettings();
    }
  }

  @override
  bool operator ==(Object other) =>
      other is LinkVrSettings &&
      other.environment == environment &&
      other.panel == panel &&
      other.video == video;

  @override
  int get hashCode => Object.hash(environment, panel, video);
}
