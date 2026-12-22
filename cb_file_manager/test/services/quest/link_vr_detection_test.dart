import 'dart:io';

import 'package:cb_file_manager/services/quest/link_vr_detection.dart';
import 'package:cb_file_manager/services/quest/link_vr_mode_history.dart';
import 'package:cb_file_manager/services/quest/link_vr_settings.dart';
import 'package:cb_file_manager/services/quest/quest_platform.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const flat = QuestVrProjection.flatScreen;
  const half = QuestVrProjection.sphere180;
  const full = QuestVrProjection.sphere360;
  const sbs = QuestVrStereo.sideBySide;
  const tb = QuestVrStereo.topBottom;
  const mono = QuestVrStereo.mono;

  for (final entry in {
    'studio@ABVR-1234_1_8K.mp4': const QuestVrLayout(half, sbs),
    'VR180RL.mp4': const QuestVrLayout(half, sbs),
    'concert%20360%20Top%20and%20Bottom.mp4': const QuestVrLayout(full, tb),
    'studio@ABVR-42_360_mono_8K.mp4': const QuestVrLayout(full, mono),
    'ordinary_8K.mp4': QuestVrLayout.flat2d,
    'camera_VR180SBS_8K.mp4': const QuestVrLayout(half, sbs),
    'camera.180°-over-under.webm': const QuestVrLayout(half, tb),
    'clip.180x180_3dh.mkv': const QuestVrLayout(half, sbs),
    'clip.VR180.Mono.mp4': const QuestVrLayout(half, mono),
    'clip_360x180_3dv.mp4': const QuestVrLayout(full, tb),
    'clip 360TB.mkv': const QuestVrLayout(full, tb),
    'clip LR360.mp4': const QuestVrLayout(full, sbs),
    'clip.VR360.mp4': const QuestVrLayout(full, mono),
    'clip [Side by Side].mp4': const QuestVrLayout(flat, sbs),
    'clip.Full-TB.mp4': const QuestVrLayout(flat, tb),
    'clip_360p_1800_8K.mp4': QuestVrLayout.flat2d,
    r'C:\360\VR180\ordinary_1920x1080.mp4': QuestVrLayout.flat2d,
  }.entries) {
    test('detects layout from ${entry.key}', () {
      expect(LinkVrDetection.resolve(entry.key).layout, entry.value);
    });
  }

  test('frame packing and reverse eye order survive the initial layout', () {
    expect(
      LinkVrDetection.resolve('film.hsbs.mkv').mode.stereoSize,
      LinkVrStereoSize.half,
    );
    expect(
      LinkVrDetection.resolve('film.fou.mkv').mode.stereoSize,
      LinkVrStereoSize.full,
    );
    expect(LinkVrDetection.resolve('film.180_RL.mkv').mode.swapEyes, isTrue);
    expect(LinkVrDetection.resolve('film.360_BT.mkv').mode.swapEyes, isTrue);
  });

  test('container stereo overrides a conflicting stereo suffix', () {
    final detected = LinkVrDetection.resolve(
      'movie.360_SBS.mkv',
      metadata:
          'Stream #0:0: Video: h264, 1920x1080\n stereo_mode : bottom_top\n Stereo 3D: top and bottom, view: packed (inverted)',
    );
    expect(detected.mode.swapEyes, isTrue);
    expect(detected.layout, const QuestVrLayout(full, tb));
    expect(detected.sample, isFalse);
  });

  test('equirectangular metadata combines with per-eye resolution', () {
    LinkVrDetection read(String size, String stereo) => LinkVrDetection.resolve(
      'untagged.mov',
      metadata:
          'Stream #0:0: Video: hevc, $size\n Spherical Mapping: equirectangular\n Stereo 3D: $stereo',
    );
    expect(
      read('8192x4096', 'side by side').layout,
      const QuestVrLayout(half, sbs),
    );
    expect(
      read('4096x4096', 'top and bottom').layout,
      const QuestVrLayout(full, tb),
    );
    expect(read('3840x1920', '2D').layout, const QuestVrLayout(full, mono));
    expect(
      LinkVrDetection.resolve(
        'film.mp4',
        metadata: 'Stream #0:0: Video: hevc, 3840x1920',
      ).layout,
      QuestVrLayout.flat2d,
    );
  });

  test(
    'network sources use the display name without reopening the URL',
    () async {
      final detected = await LinkVrDetection.detect(
        'http://127.0.0.1/stream/1',
        'concert.vr180.ou',
      );
      expect(detected.layout, const QuestVrLayout(half, tb));
      expect(detected.sample, isFalse);
    },
  );

  test('VR name and 2:1 metadata start at 180 SBS but allow frame checks', () {
    const size = 'Stream #0:0: Video: hevc, 8192x4096';
    final mode = LinkVrDetection.resolve('ABVR-042.mp4', metadata: size);
    expect(mode.layout, const QuestVrLayout(half, sbs));
    expect(mode.sample, isTrue);
    expect(
      LinkVrDetection.resolve('film_8K.mp4', metadata: size).layout,
      QuestVrLayout.flat2d,
    );
    expect(
      LinkVrDetection.resolve(
        'ABVR-042_8K.mp4',
        metadata: '$size\nstereo_mode: mono',
      ).mode.stereo,
      mono,
    );
    expect(
      LinkVrDetection.resolve(
        'ABVR-042_8K.mp4',
        metadata: '$size\nSpherical Mapping: equirectangular',
      ).layout,
      const QuestVrLayout(full, mono),
    );
  });

  test(
    'manual modes persist per file and Auto forgets only that file',
    () async {
      SharedPreferences.setMockInitialValues({});
      const a = r'C:\Media\clip.mp4';
      const b = r'C:\Other\clip.mp4';
      const choice = LinkVrVideoMode(
        stereo: tb,
        swapEyes: true,
        aspect: 16 / 9,
        stereoSize: LinkVrStereoSize.half,
      );
      await LinkVrModeHistory.save(a, choice);
      final selected = await LinkVrDetection.forPlayback(
        'c:/media/clip.mp4',
        'clip.360.SBS.mp4',
      );
      expect(selected.mode, choice);
      expect(selected.sample, isFalse);
      expect((await LinkVrModeHistory.read(b)).saved, isNull);
      expect((await LinkVrModeHistory.read(b)).last, choice);
      const other = LinkVrVideoMode(projection: full, stereo: sbs);
      await LinkVrModeHistory.save(b, other);
      await LinkVrModeHistory.save(a, null);
      expect((await LinkVrModeHistory.read(a)).saved, isNull);
      expect((await LinkVrModeHistory.read(b)).saved, other);
    },
  );

  test('only choices for the playing video can override the mode', () {
    const mode = LinkVrVideoMode(swapEyes: true);
    expect(LinkVrModeHistory.parseChoice(['6', '1', '1'], '5', mode), isNull);
    expect(LinkVrModeHistory.parseChoice(['5', '1', '99'], '5', mode), isNull);
    expect(
      LinkVrModeHistory.parseChoice(['5', '1', '1'], '5', mode),
      mode.copyWith(stereo: sbs, projection: half),
    );
  });

  final realFile = Platform.environment['CB_VR_8K_FILE'];
  if (realFile != null) {
    test('local 8K VR fixture opens in 180 SBS using bundled FFmpeg', () async {
      final result = await LinkVrDetection.probe(
        'build/windows/x64/runner/Release/ffmpeg.exe',
        realFile,
        File(realFile).uri.pathSegments.last,
      );
      expect(result.layout, const QuestVrLayout(half, sbs));
      expect(result.sample, isTrue);
    });
  }
  final samples = Platform.environment['CB_VR_PROBE_SAMPLES'];
  if (samples != null) {
    test('bundled FFmpeg reads both stereo orders from local MKVs', () async {
      const exe = 'build/windows/x64/runner/Release/ffmpeg.exe';
      final a = await LinkVrDetection.probe(
        exe,
        '$samples/tagged.mkv',
        'movie.mkv',
      );
      final b = await LinkVrDetection.probe(
        exe,
        '$samples/reversed.mkv',
        'movie.mkv',
      );
      expect(a.layout, const QuestVrLayout(flat, sbs));
      expect(a.mode.swapEyes, isFalse);
      expect(b.layout, const QuestVrLayout(flat, tb));
      expect(b.mode.swapEyes, isTrue);
    });
  }
}
