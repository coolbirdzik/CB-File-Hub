import 'dart:io';

import 'package:cb_file_manager/services/media/vr_video_shader.dart';
import 'package:cb_file_manager/services/quest/link_vr_player.dart';
import 'package:cb_file_manager/services/quest/quest_platform.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('exit codes match windows/vr_mode/common.h', () {
    expect(LinkVrResult.fromExitCode(0), LinkVrResult.ok);
    expect(LinkVrResult.fromExitCode(2), LinkVrResult.noRuntime);
    expect(LinkVrResult.fromExitCode(3), LinkVrResult.noHeadset);
    expect(LinkVrResult.fromExitCode(4), LinkVrResult.videoFailed);
    expect(LinkVrResult.fromExitCode(5), LinkVrResult.graphics);
    expect(LinkVrResult.fromExitCode(6), LinkVrResult.badArguments);
    expect(LinkVrResult.fromExitCode(-1), LinkVrResult.error);
    expect(LinkVrResult.fromExitCode(99), LinkVrResult.error);
  });

  test('arguments carry the layout indices the helper expects', () {
    final args = LinkVrPlayer.arguments(
      source: r'C:\Videos\clip 180 SBS.mp4',
      layout: QuestVrLayout.fromProjectionMode(VrProjectionMode.vr180Sbs),
      position: const Duration(seconds: 42),
      title: 'clip 180 SBS.mp4',
      waitingText: 'waiting',
    );
    expect(args, [
      '--source',
      r'C:\Videos\clip 180 SBS.mp4',
      '--projection',
      '1',
      '--stereo',
      '1',
      '--position-ms',
      '42000',
      '--title',
      'clip 180 SBS.mp4',
      '--text-waiting',
      'waiting',
    ]);
  });

  test(
    'runtime detection reads the registry without throwing',
    () => expect(LinkVrPlayer.hasOpenXrRuntime(), isA<bool>()),
    skip: !Platform.isWindows,
  );

  test('negative positions start at zero', () {
    final args = LinkVrPlayer.arguments(
      source: 'http://127.0.0.1:8080/v.mp4',
      layout: QuestVrLayout.flat2d,
      position: const Duration(seconds: -3),
    );
    expect(args.sublist(2), [
      '--projection',
      '0',
      '--stereo',
      '0',
      '--position-ms',
      '0',
    ]);
  });
}
