import 'dart:convert';
import 'dart:io';

import 'package:cb_file_manager/services/quest/link_vr_mode_history.dart';
import 'package:cb_file_manager/services/quest/link_vr_player.dart';
import 'package:cb_file_manager/services/quest/link_vr_settings.dart';
import 'package:cb_file_manager/services/quest/link_vr_subtitles.dart';
import 'package:cb_file_manager/services/quest/quest_platform.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('handoff preserves mute, volume, speed, audio and filter levels', () {
    const state = LinkVrPlayback(
      volume: 68,
      muted: true,
      speed: 1.25,
      loop: true,
      audioId: '2',
      brightness: .9,
      saturation: 1.2,
    );
    final args = LinkVrPlayer.arguments(
      source: 'demo.mp4',
      layout: QuestVrLayout.flat2d,
      playback: state,
    );
    expect(args.sublist(args.length - 2), [
      '--playback',
      '68,1,125,1,2,-10,0,20',
    ]);
  });

  test('discard stale media clocks, including after close', () {
    final feed = LinkVrSubtitles('demo.mp4', '9', (_) => fail('stale cue'));
    final fields = 'caption-clock\t8\t1000\t40000\t0\t100\t0'.split('\t');
    feed.receive(fields);
    expect(LinkVrSubtitles.activeSource.value, isNull);
    feed.dispose();
    feed.receive(fields..[1] = '9');
    expect(LinkVrSubtitles.activeSource.value, isNull);
  });

  test('VR clock preserves media time, track, rate and signed delay', () async {
    final clock = LinkVrSubtitleClock();
    addTearDown(clock.dispose);
    final fields = 'caption-clock\t7\t9905\t40000\t1\t125\t-250'.split('\t');
    expect(clock.update(fields, '6'), isFalse);
    expect(clock.update(fields, '7'), isTrue);
    expect(clock.state.position.inMilliseconds, 9905);
    expect(clock.state.duration.inMilliseconds, 40000);
    expect(clock.state.track.audio.id, '1');
    expect(clock.state.rate, 1.25);
    expect(clock.delay, -250);
    final changed = clock.stream.track.first;
    expect(clock.update(fields..[4] = '2', '7'), isTrue);
    expect((await changed).audio.id, '2');
    expect(clock.update(fields..[2] = 'bad', '7'), isFalse);
    expect(clock.state.position.inMilliseconds, 9905);
  });

  test('bilingual text and empty cues stay within one bridge record', () {
    expect(
      LinkVrSubtitles.line('5', 'ready', 'Hello\r\nXin\tchào\nstop'),
      'caption\t5\tready\tHello\tXin chào\tstop',
    );
    expect(LinkVrSubtitles.line('5', 'off', ''), 'caption\t5\toff\t');
  });

  test(
    'the standalone bridge accepts only the matching greeting and releases ownership',
    () async {
      SharedPreferences.setMockInitialValues({'ai_subtitles_enabled': false});
      const path = r'C:\video\demo.mp4';
      final returned = <Duration>[];
      final server = await LinkVrCaptionServer.start(
        path,
        onReturn: returned.add,
      );
      addTearDown(server.close);
      final rejected = await Socket.connect(
        InternetAddress.loopbackIPv4,
        server.port,
      );
      addTearDown(rejected.destroy);
      rejected.writeln('hello\tinvalid');
      await rejected.drain<void>().timeout(const Duration(seconds: 5));
      expect(LinkVrSubtitles.activeSource.value, isNull);

      final socket = await Socket.connect(
        InternetAddress.loopbackIPv4,
        server.port,
      );
      addTearDown(socket.destroy);
      final response = socket
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .first;
      socket.writeln('hello\t${server.token}');
      socket.writeln('mode-chosen\t0\t2\t2');
      socket.writeln('mode-chosen\t0\t1\t1');
      socket.writeln('caption-clock\t0\t1000\t90000\t0\t100\t0');
      expect(
        await response.timeout(const Duration(seconds: 10)),
        'caption\t0\toff\t',
      );
      expect(LinkVrSubtitles.activeSource.value, path);
      expect(
        (await LinkVrModeHistory.read(path)).saved,
        const LinkVrVideoMode(
          projection: QuestVrProjection.sphere180,
          stereo: QuestVrStereo.sideBySide,
        ),
      );
      server.close();
      server.close();
      expect(returned, [const Duration(seconds: 1)]);
      expect(LinkVrSubtitles.activeSource.value, isNull);
    },
  );
}
