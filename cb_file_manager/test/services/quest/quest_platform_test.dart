import 'dart:io';

import 'package:cb_file_manager/services/media/vr_video_shader.dart';
import 'package:cb_file_manager/services/quest/quest_platform.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('QuestVrLayout.fromProjectionMode', () {
    test('maps every in-panel preset to the headset player', () {
      const expected = {
        VrProjectionMode.off: QuestVrLayout(
          QuestVrProjection.flatScreen,
          QuestVrStereo.mono,
        ),
        VrProjectionMode.sbsMono: QuestVrLayout(
          QuestVrProjection.flatScreen,
          QuestVrStereo.sideBySide,
        ),
        VrProjectionMode.ouMono: QuestVrLayout(
          QuestVrProjection.flatScreen,
          QuestVrStereo.topBottom,
        ),
        VrProjectionMode.vr180Sbs: QuestVrLayout(
          QuestVrProjection.sphere180,
          QuestVrStereo.sideBySide,
        ),
        VrProjectionMode.vr180Ou: QuestVrLayout(
          QuestVrProjection.sphere180,
          QuestVrStereo.topBottom,
        ),
        VrProjectionMode.vr360Mono: QuestVrLayout(
          QuestVrProjection.sphere360,
          QuestVrStereo.mono,
        ),
        VrProjectionMode.vr360Sbs: QuestVrLayout(
          QuestVrProjection.sphere360,
          QuestVrStereo.sideBySide,
        ),
        VrProjectionMode.vr360Ou: QuestVrLayout(
          QuestVrProjection.sphere360,
          QuestVrStereo.topBottom,
        ),
      };
      expect(expected.keys, containsAll(VrProjectionMode.values));
      for (final entry in expected.entries) {
        expect(
          QuestVrLayout.fromProjectionMode(entry.key),
          entry.value,
          reason: entry.key.name,
        );
      }
    });

    test('native indices stay in sync with vr_player.cpp', () {
      expect(QuestVrProjection.flatScreen.index, 0);
      expect(QuestVrProjection.sphere180.index, 1);
      expect(QuestVrProjection.sphere360.index, 2);
      expect(QuestVrStereo.mono.index, 0);
      expect(QuestVrStereo.sideBySide.index, 1);
      expect(QuestVrStereo.topBottom.index, 2);
    });

    test('file-name guesses reach the right headset layout', () {
      QuestVrLayout guess(String name) => QuestVrLayout.fromProjectionMode(
        VrVideoShader.detectHintFromFileName(name),
      );
      expect(guess('trip_360.mp4').projection, QuestVrProjection.sphere360);
      expect(
        guess('concert_VR180_LR.mp4'),
        const QuestVrLayout(
          QuestVrProjection.sphere180,
          QuestVrStereo.sideBySide,
        ),
      );
      expect(
        guess('Movie.2019.HSBS.mkv'),
        const QuestVrLayout(
          QuestVrProjection.flatScreen,
          QuestVrStereo.sideBySide,
        ),
      );
      expect(guess('holiday.mp4'), QuestVrLayout.flat2d);
    });
  });

  group('QuestVrSource.from', () {
    test('accepts local files and content URIs only', () {
      final file = QuestVrSource.from(file: File('/sdcard/Movies/a.mp4'));
      expect(file?.value, '/sdcard/Movies/a.mp4');
      expect(file?.type, 'file');

      final content = QuestVrSource.from(
        uri: 'content://media/external/video/media/12',
      );
      expect(content?.type, 'content');

      final fileUri = QuestVrSource.from(
        uri: 'file:///sdcard/Movies/b%20c.mp4',
      );
      expect(fileUri?.value, '/sdcard/Movies/b c.mp4');
      expect(fileUri?.type, 'file');

      // Streams served by the in-app HTTP server die with the panel.
      expect(QuestVrSource.from(uri: 'http://127.0.0.1:8080/v.mp4'), isNull);
      expect(QuestVrSource.from(uri: 'smb://nas/share/v.mp4'), isNull);
      expect(QuestVrSource.from(), isNull);
    });
  });

  group('QuestPlatform', () {
    const channel = MethodChannel('cb_file_manager/quest');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    tearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      QuestPlatform.debugOverride(isHorizonOs: false, vrPlayerAvailable: false);
    });

    test('launch is refused without the VR player', () async {
      var called = false;
      messenger.setMockMethodCallHandler(channel, (call) async {
        called = true;
        return true;
      });
      QuestPlatform.debugOverride(vrPlayerAvailable: false);
      final started = await QuestPlatform.launchVrVideo(
        QuestVrSource.from(file: File('/sdcard/a.mp4'))!,
        QuestVrLayout.flat2d,
      );
      expect(started, isFalse);
      expect(called, isFalse);
    });

    test('launch sends the layout indices and position', () async {
      MethodCall? sent;
      messenger.setMockMethodCallHandler(channel, (call) async {
        sent = call;
        return true;
      });
      QuestPlatform.debugOverride(vrPlayerAvailable: true);
      final started = await QuestPlatform.launchVrVideo(
        QuestVrSource.from(file: File('/sdcard/a_360_TB.mp4'))!,
        QuestVrLayout.fromProjectionMode(VrProjectionMode.vr360Ou),
        position: const Duration(seconds: 42),
      );
      expect(started, isTrue);
      expect(sent?.method, 'launchVrVideo');
      expect(sent?.arguments, {
        'source': '/sdcard/a_360_TB.mp4',
        'sourceType': 'file',
        'projection': 2,
        'stereo': 2,
        'positionMs': 42000,
      });
    });

    test('a failing channel reports false instead of throwing', () async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(code: 'ERR');
      });
      QuestPlatform.debugOverride(vrPlayerAvailable: true);
      expect(
        await QuestPlatform.launchVrVideo(
          QuestVrSource.from(file: File('/sdcard/a.mp4'))!,
          QuestVrLayout.flat2d,
        ),
        isFalse,
      );
    });
  });
}
