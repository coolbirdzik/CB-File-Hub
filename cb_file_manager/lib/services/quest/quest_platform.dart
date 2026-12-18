import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../media/vr_video_shader.dart';
import '../pc_link/pc_link_protocol.dart';

/// Sphere or flat screen for the immersive player. Indices match
/// `Projection` in android/app/src/main/cpp/vr/vr_player.cpp.
enum QuestVrProjection { flatScreen, sphere180, sphere360 }

/// Eye layout of the decoded frame. Indices match `Stereo` in vr_player.cpp and windows/vr_mode/common.h.
enum QuestVrStereo { mono, sideBySide, topBottom }

/// How the immersive Quest player maps a video.
@immutable
class QuestVrLayout {
  const QuestVrLayout(this.projection, this.stereo);

  final QuestVrProjection projection;
  final QuestVrStereo stereo;

  static const flat2d = QuestVrLayout(
    QuestVrProjection.flatScreen,
    QuestVrStereo.mono,
  );

  /// Maps the in-panel VR presets (also used for file-name detection, see
  /// [VrVideoShader.detectHintFromFileName]) to the headset player. In the
  /// panel, `sbsMono`/`ouMono` show one eye of a 3D movie; in the headset the
  /// same files play as real 3D on a flat screen.
  factory QuestVrLayout.fromProjectionMode(VrProjectionMode mode) =>
      switch (mode) {
        VrProjectionMode.off => flat2d,
        VrProjectionMode.sbsMono => const QuestVrLayout(
          QuestVrProjection.flatScreen,
          QuestVrStereo.sideBySide,
        ),
        VrProjectionMode.ouMono => const QuestVrLayout(
          QuestVrProjection.flatScreen,
          QuestVrStereo.topBottom,
        ),
        VrProjectionMode.vr180Sbs => const QuestVrLayout(
          QuestVrProjection.sphere180,
          QuestVrStereo.sideBySide,
        ),
        VrProjectionMode.vr180Ou => const QuestVrLayout(
          QuestVrProjection.sphere180,
          QuestVrStereo.topBottom,
        ),
        VrProjectionMode.vr360Mono => const QuestVrLayout(
          QuestVrProjection.sphere360,
          QuestVrStereo.mono,
        ),
        VrProjectionMode.vr360Sbs => const QuestVrLayout(
          QuestVrProjection.sphere360,
          QuestVrStereo.sideBySide,
        ),
        VrProjectionMode.vr360Ou => const QuestVrLayout(
          QuestVrProjection.sphere360,
          QuestVrStereo.topBottom,
        ),
      };

  @override
  bool operator ==(Object other) =>
      other is QuestVrLayout &&
      other.projection == projection &&
      other.stereo == stereo;

  @override
  int get hashCode => Object.hash(projection, stereo);

  @override
  String toString() => 'QuestVrLayout(${projection.name}, ${stereo.name})';
}

/// A video the immersive player can open by itself. The player runs in its
/// own process after the panel (and its Flutter engine) is finished, so the
/// in-app HTTP server that streams SMB/FTP/WebDAV is gone by then. Local
/// files, `content://` URIs and PC Link file URLs qualify: a PC Link URL is
/// served by the PC, not by this app.
@immutable
class QuestVrSource {
  const QuestVrSource._(this.value, this.type);

  final String value;

  /// `file`, `content` or `url`, as VrVideoActivity.kt expects.
  final String type;

  static QuestVrSource? from({File? file, String? uri}) {
    if (file != null && file.path.startsWith('/')) {
      return QuestVrSource._(file.path, 'file');
    }
    final text = uri?.trim() ?? '';
    if (text.startsWith('content://')) return QuestVrSource._(text, 'content');
    if (text.startsWith('http://') || text.startsWith('https://')) {
      final parsed = Uri.tryParse(text);
      return parsed != null && parsed.path.startsWith('$pcLinkApiPrefix/file/')
          ? QuestVrSource._(text, 'url')
          : null;
    }
    if (text.startsWith('file://')) {
      final path = Uri.tryParse(text)?.toFilePath(windows: false);
      if (path != null && path.startsWith('/')) {
        return QuestVrSource._(path, 'file');
      }
    }
    if (text.startsWith('/')) return QuestVrSource._(text, 'file');
    return null;
  }
}

/// Meta Quest (Horizon OS) integration. See docs/features/13-meta-quest.md.
class QuestPlatform {
  QuestPlatform._();

  /// The APK was built with `--dart-define=CB_QUEST=true` (Horizon Store build).
  static const bool isQuestBuild = bool.fromEnvironment('CB_QUEST');

  static const MethodChannel _channel = MethodChannel('cb_file_manager/quest');

  static bool _isHorizonOs = false;
  static bool _vrPlayerAvailable = false;

  /// Running on Horizon OS, as reported by its system features.
  static bool get isHorizonOs => _isHorizonOs;

  /// Quest build or Horizon OS device: no Google Mobile Services, no Play
  /// Store, no phone-style picture-in-picture.
  static bool get isQuest => isQuestBuild || _isHorizonOs;

  /// The immersive player activity is in this APK.
  static bool get vrPlayerAvailable => _vrPlayerAvailable;

  /// Queries the Android side once at startup; a no-op elsewhere.
  static Future<void> init() async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      final info = await _channel.invokeMapMethod<String, Object?>('getInfo');
      _isHorizonOs = info?['isHorizonOs'] == true;
      _vrPlayerAvailable = info?['vrPlayerAvailable'] == true;
    } on MissingPluginException {
      // Tests and engines without MainActivity's channel.
    } on PlatformException catch (e) {
      debugPrint('QuestPlatform: getInfo failed: $e');
    }
  }

  @visibleForTesting
  static void debugOverride({bool? isHorizonOs, bool? vrPlayerAvailable}) {
    if (isHorizonOs != null) _isHorizonOs = isHorizonOs;
    if (vrPlayerAvailable != null) _vrPlayerAvailable = vrPlayerAvailable;
  }

  /// Starts the immersive player. On success Android finishes this panel
  /// (exclusive hybrid mode); the tab workspace is restored when it returns.
  static Future<bool> launchVrVideo(
    QuestVrSource source,
    QuestVrLayout layout, {
    Duration position = Duration.zero,
  }) async {
    if (!_vrPlayerAvailable) return false;
    try {
      return await _channel.invokeMethod<bool>('launchVrVideo', {
            'source': source.value,
            'sourceType': source.type,
            'projection': layout.projection.index,
            'stereo': layout.stereo.index,
            'positionMs': position.inMilliseconds,
          }) ??
          false;
    } on PlatformException catch (e) {
      debugPrint('QuestPlatform: launchVrVideo failed: $e');
      return false;
    }
  }
}
