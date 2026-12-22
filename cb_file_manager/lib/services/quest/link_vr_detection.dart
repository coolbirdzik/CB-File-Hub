import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'link_vr_mode_history.dart';
import 'link_vr_settings.dart';
import 'quest_platform.dart';

/// A named or tagged stereo layout is final. Otherwise the renderer can
/// compare the two halves of a decoded frame once playback starts.
class LinkVrDetection {
  const LinkVrDetection(this.mode, {this.sample = false});
  final LinkVrVideoMode mode;
  final bool sample;
  QuestVrLayout get layout => QuestVrLayout(mode.projection, mode.stereo);

  /// The browser opens immediately, without the launch dialog's Auto picker.
  static Future<LinkVrDetection> forPlayback(String source, String name) async {
    final saved = (await LinkVrModeHistory.read(source)).saved;
    if (saved != null) return LinkVrDetection(saved);
    return detect(source, name);
  }

  static Future<LinkVrDetection> detect(String source, String name) async {
    final hint = resolve(name);
    if (!Platform.isWindows ||
        !p.windows.isAbsolute(source) ||
        !const {
          '.mp4',
          '.m4v',
          '.mov',
          '.mkv',
          '.webm',
          '.avi',
          '.m2ts',
        }.contains(p.extension(source).toLowerCase())) {
      return hint;
    }
    // Read local container metadata without decoding or writing video.
    // Never open a stream a second time or block launching on a slow share.
    try {
      final ffmpeg = p.join(
        p.dirname(Platform.resolvedExecutable),
        'ffmpeg.exe',
      );
      return await probe(
        ffmpeg,
        source,
        name,
      ).timeout(const Duration(milliseconds: 1200), onTimeout: () => hint);
    } on ProcessException {
      return hint;
    } on IOException {
      return hint;
    }
  }

  static Future<LinkVrDetection> probe(
    String executable,
    String source,
    String name,
  ) async {
    final process = await Process.start(executable, [
      '-nostdin',
      '-hide_banner',
      '-protocol_whitelist',
      'file',
      '-probesize',
      '4M',
      '-analyzeduration',
      '1000000',
      '-i',
      source,
      '-map',
      '0:V:0',
      '-c',
      'copy',
      '-frames:v',
      '0',
      '-f',
      'null',
      '-',
    ]);
    final timer = Timer(const Duration(seconds: 1), process.kill);
    try {
      final bytes = <int>[];
      await Future.wait([
        process.stdout.drain<void>(),
        process.stderr.forEach((chunk) {
          if (bytes.length < 65536) {
            bytes.addAll(chunk.take(65536 - bytes.length));
          }
        }),
        process.exitCode.then<void>((_) {}),
      ]);
      return resolve(name, metadata: utf8.decode(bytes, allowMalformed: true));
    } finally {
      timer.cancel();
    }
  }

  static LinkVrDetection resolve(String name, {String metadata = ''}) {
    // Split compound tags such as VR180SBS and 360TB. Keep resolutions
    // (360p, 1920x1080) and unrelated numbers out of the token set.
    final tags = p
        .basename(Uri.tryParse(name)?.pathSegments.lastOrNull ?? name)
        .toLowerCase()
        .replaceAll(RegExp(r'360[x×_]180|360[x×]360'), ' 360 ')
        .replaceAll(RegExp(r'180[x×]180'), ' 180 ')
        .replaceAllMapped(
          RegExp(
            r'(?:^|[^a-z0-9])(vr)?(180|360)(?=sbs|tb|ou|lr|rl|bt|3dh|3dv|mono|deg|3d)',
          ),
          (m) => ' ${m[2]} ',
        )
        .replaceAllMapped(
          RegExp(r'(sbs|tb|ou|lr|rl|bt|3dh|3dv|mono)(180|360)(?!\d)'),
          (m) => ' ${m[1]} ${m[2]} ',
        )
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .trim();
    bool has(String alternatives) =>
        RegExp('(?:^| )($alternatives)(?: |\$)').hasMatch(tags);
    final is360 = has('vr360|360|360deg|360degrees');
    final is180 = !is360 && has('vr180|180|180deg|180degrees');
    final sbs = has(
      'sbs|hsbs|fsbs|lr|rl|3dh|3dsbs|sbs3d|side by side|sidebyside|left right|right left',
    );
    final tb = has(
      'ou|tb|bt|3dv|hou|htb|fou|ftb|3dou|3dtb|over under|overunder|top bottom|topbottom|top and bottom|bottom top',
    );
    final info = metadata.toLowerCase().split('stream mapping:').first;
    final stereoTag = RegExp(
      r'^\s*stereo_mode\s*:\s*([a-z_]+)',
      multiLine: true,
    ).firstMatch(info)?[1];
    final stereoData =
        RegExp(
          r'^\s*stereo 3d:\s*([^\r\n]+)',
          multiLine: true,
        ).firstMatch(info)?[1] ??
        '';
    final spherical = RegExp(
      r'^\s*(?:spherical mapping|spherical|projection_type)\s*:\s*equirectangular',
      multiLine: true,
    ).hasMatch(info);
    final dimension = RegExp(
      r'video:[^\r\n]*?(\d{3,5})x(\d{3,5})\b',
    ).firstMatch(info);
    final ratio = dimension == null
        ? 0.0
        : int.parse(dimension[1]!) / int.parse(dimension[2]!);
    final sideBySide =
        stereoTag == 'left_right' ||
        stereoTag == 'right_left' ||
        stereoData.startsWith('side by side');
    final topBottom =
        stereoTag == 'top_bottom' ||
        stereoTag == 'bottom_top' ||
        stereoData.startsWith('top and bottom');
    final mono = stereoTag == 'mono' || stereoData.startsWith('2d');
    final explicit = sideBySide || topBottom || mono;
    final sphericalTag = spherical || has('equirectangular|equirect|erp');
    // Some cameras and catalogues end a series code in VR but omit the
    // packing tag. Two square eyes make a 2:1 frame. A conventional 2:1
    // movie without a VR hint still needs evidence from decoded frames.
    final vrName = has('vr|[a-z]{2,12}vr');
    final likely180 =
        !is360 &&
        !sphericalTag &&
        !has('flat|2d|mono') &&
        !tb &&
        !topBottom &&
        !mono &&
        vrName &&
        (dimension == null
            ? has('6k|7k|8k|12k')
            : int.parse(dimension[1]!) >= 3840 && (ratio - 2).abs() < .05);
    final stereo = sideBySide
        ? QuestVrStereo.sideBySide
        : topBottom
        ? QuestVrStereo.topBottom
        : mono || has('mono|2d')
        ? QuestVrStereo.mono
        : tb
        ? QuestVrStereo.topBottom
        : sbs || is180 || likely180
        ? QuestVrStereo.sideBySide
        : QuestVrStereo.mono;
    final eyeRatio =
        ratio *
        switch (stereo) {
          QuestVrStereo.sideBySide => 0.5,
          QuestVrStereo.topBottom => 2.0,
          QuestVrStereo.mono => 1.0,
        };
    // Full-width stereoscopic panoramas often carry only a stereo tag.
    // A square eye covers 180°, an eye twice as wide covers 360°.
    final packedPanorama =
        stereo != QuestVrStereo.mono &&
        dimension != null &&
        int.parse(dimension[1]!) >= 1920 &&
        !has('flat|hsbs|hou|htb|half');
    final projection = is180 || likely180
        ? QuestVrProjection.sphere180
        : is360
        ? QuestVrProjection.sphere360
        : (sphericalTag || packedPanorama) && (eyeRatio - 1).abs() < .025
        ? QuestVrProjection.sphere180
        : sphericalTag || (packedPanorama && (eyeRatio - 2).abs() < .05)
        ? QuestVrProjection.sphere360
        : QuestVrProjection.flatScreen;
    final reversed = explicit
        ? stereoTag == 'right_left' ||
              stereoTag == 'bottom_top' ||
              stereoData.contains('inverted')
        : has('rl|bt|right left|bottom top');
    return LinkVrDetection(
      LinkVrVideoMode(
        projection: projection,
        stereo: stereo,
        swapEyes: stereo != QuestVrStereo.mono && reversed,
        stereoSize: has('hsbs|hou|htb|half sbs|half ou|half tb')
            ? LinkVrStereoSize.half
            : has('fsbs|fou|ftb|full sbs|full ou|full tb')
            ? LinkVrStereoSize.full
            : LinkVrStereoSize.auto,
      ),
      sample: !explicit && !sbs && !tb && !has('mono|2d|flat'),
    );
  }
}
