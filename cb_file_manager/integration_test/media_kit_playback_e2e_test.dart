import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cb_file_manager/services/media/media_kit_playback.dart';
import 'package:cb_file_manager/helpers/core/user_preferences.dart';
import 'package:cb_file_manager/ui/components/video/video_player/video_player.dart'
    as app;
import 'package:cb_file_manager/ui/components/video/video_player/video_player_fast_seek.dart';
import 'package:cb_file_manager/config/languages/app_localizations_delegate.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalMaterialLocalizations, GlobalCupertinoLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:media_kit_video/media_kit_video.dart' as mk;
import 'e2e_helpers.dart';
import 'media_kit_seek_observation.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  registerE2EAppSandbox();

  // A missing/unavailable audio device (headless CI runner, no sound card)
  // does not stop mpv decoding and playing video, it just plays silently —
  // see the matching filter in video_player.dart. Tests that listen to
  // player.stream.error directly (bypassing that widget) need the same
  // filter so they don't fail on an environment limitation unrelated to the
  // playback behavior under test.
  bool isBenignAudioDeviceError(String error) {
    final lower = error.toLowerCase();
    return lower.contains('audio device') || lower.contains('no sound');
  }

  Future<void> waitFor(
    WidgetTester tester,
    bool Function() condition, {
    String reason = 'media_kit did not reach the expected state',
    String Function()? diagnostics,
  }) async {
    for (var i = 0; i < 300 && !condition(); i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(
      condition(),
      isTrue,
      reason: '$reason${diagnostics == null ? '' : '\n${diagnostics()}'}',
    );
  }

  final sample = File(
    '${Directory.current.path}/integration_test/samples/file_example_MP4_1920_18MG.mp4',
  ).absolute;

  Future<void> exercise(WidgetTester tester, String source) async {
    final player = PlaybackPlayer();
    final errors = <String>[];
    final subscription = player.stream.error.listen((e) {
      if (!isBenignAudioDeviceError(e)) errors.add(e);
    });
    final video = PlaybackVideoController(player);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PlaybackVideo(controller: video)),
      ),
    );
    await player.open(PlaybackMedia(source), play: false);
    await player.setVolume(23);
    await player.seek(const Duration(seconds: 2));
    try {
      await waitFor(
        tester,
        () =>
            player.state.duration > Duration.zero &&
            player.state.position.inMilliseconds >= 1800,
      );
      await waitFor(
        tester,
        () => !player.state.playing && player.state.volume == 23,
      );
      expect(errors, isEmpty);
      await player.play();
      await waitFor(
        tester,
        () =>
            player.state.playing && player.state.position.inMilliseconds > 2500,
      );
      await player.pause();
      await waitFor(tester, () => !player.state.playing);
      await player.seek(const Duration(seconds: 5));
      await waitFor(
        tester,
        () => (player.state.position.inMilliseconds - 5000).abs() < 500,
      );
      final png = await player.screenshot();
      expect(png, isNotNull);
      final codec = await ui.instantiateImageCodec(png!);
      final frame = await codec.getNextFrame();
      expect(frame.image.width, greaterThan(100));
      expect(frame.image.height, greaterThan(100));
      final pixels = await frame.image.toByteData();
      expect(pixels, isNotNull);
      // Reject a black/constant frame: snapshots must contain decoded video.
      expect(pixels!.buffer.asUint8List().toSet().length, greaterThan(16));
      frame.image.dispose();
      codec.dispose();
      // EOF pauses native playback. Seeking back must clear completed before
      // resuming, or NativePlayer.play would restart this clip at zero.
      await player.seek(
        player.state.duration - const Duration(milliseconds: 300),
      );
      await player.play();
      await waitFor(tester, () => player.state.completed);
      await player.seek(const Duration(seconds: 5), exact: false);
      await waitFor(
        tester,
        () =>
            player.state.playing &&
            player.state.position.inMilliseconds >= 4500 &&
            player.state.position.inMilliseconds < 8000,
        reason: 'Seeking back from EOF must resume at the requested position',
      );
      // Reuse this player for another source without creating a second window.
      await player.open(PlaybackMedia(sample.path), play: true);
      await waitFor(
        tester,
        () =>
            player.state.playing && player.state.position.inMilliseconds > 500,
      );
      expect(errors, isEmpty);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await player.dispose();
      await subscription.cancel();
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  group('Media Kit Playback', () {
    testWidgets(
      'media_kit local playback, paused preview, seek, volume, snapshot and reuse',
      (tester) async {
        expect(sample.existsSync(), isTrue);
        await exercise(tester, sample.path);
      },
    );

    testWidgets('media_kit contain fit resizes without replacing the player', (
      tester,
    ) async {
      final player = PlaybackPlayer();
      final video = PlaybackVideoController(player);
      const viewportKey = ValueKey('video-fit-viewport');
      Future<void> mount(Size size) => tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              key: viewportKey,
              width: size.width,
              height: size.height,
              child: PlaybackVideo(controller: video),
            ),
          ),
        ),
      );
      try {
        await mount(const Size(300, 500));
        await player.open(PlaybackMedia(sample.path), play: false);
        await waitFor(
          tester,
          () =>
              player.state.width != null &&
              find.byType(Texture).evaluate().isNotEmpty,
        );
        for (final size in [const Size(300, 500), const Size(600, 350)]) {
          await mount(size);
          await tester.pump(const Duration(milliseconds: 300));
          final bounds = tester.getRect(find.byKey(viewportKey));
          final texture = tester.getRect(find.byType(Texture));
          expect(texture.width, closeTo(size.width, 1));
          expect(texture.height, closeTo(size.width * 9 / 16, 1));
          expect(texture.center.dx, closeTo(bounds.center.dx, 1));
          expect(texture.center.dy, closeTo(bounds.center.dy, 1));
          expect(
            tester.widget<mk.Video>(find.byType(mk.Video)).controller,
            same(video.controller),
          );
        }
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await player.dispose();
      }
    });

    testWidgets(
      'media_kit streams and seeks through a real Windows SMB share',
      (tester) async {
        await exercise(tester, const String.fromEnvironment('CB_E2E_SMB_URL'));
      },
      skip:
          !Platform.isWindows ||
          const String.fromEnvironment('CB_E2E_SMB_URL').isEmpty,
    );

    testWidgets(
      'media_kit survives repeated disposal while its texture is mounted',
      (tester) async {
        for (var iteration = 0; iteration < 12; iteration++) {
          final player = PlaybackPlayer();
          final errors = <String>[];
          final subscription = player.stream.error.listen((e) {
            if (!isBenignAudioDeviceError(e)) errors.add(e);
          });
          await tester.pumpWidget(
            MaterialApp(
              home: PlaybackVideo(
                key: ValueKey(iteration),
                controller: PlaybackVideoController(player),
              ),
            ),
          );
          await player.open(PlaybackMedia(sample.path));
          try {
            await waitFor(
              tester,
              () => player.state.position.inMilliseconds > 300,
            );
            await player.seek(const Duration(seconds: 5));
            await tester.pump(const Duration(milliseconds: 30));
            expect(errors, isEmpty);
            // Native disposal can race a pending raster callback during navigation,
            // closing the player, or replacing its controller.
            await player.dispose();
            await tester.pump(const Duration(milliseconds: 30));
          } finally {
            await tester.pumpWidget(const SizedBox.shrink());
            await player.dispose();
            await subscription.cancel();
          }
        }
      },
      skip: !Platform.isWindows,
    );

    testWidgets(
      'main player retains media_kit through buffering and source changes',
      (tester) async {
        final errors = <String>[];
        Widget host(Widget player) => MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: const [
            AppLocalizationsDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('en'), Locale('vi')],
          home: Scaffold(body: player),
        );
        await tester.pumpWidget(
          host(app.VideoPlayer.file(file: sample, onError: errors.add)),
        );
        await waitFor(
          tester,
          () => find.byType(mk.Video).evaluate().isNotEmpty,
        );
        final first = tester
            .widget<mk.Video>(find.byType(mk.Video))
            .controller
            .player;
        await waitFor(tester, () => first.state.position.inMilliseconds > 500);
        expect(
          tester.widget<mk.Video>(find.byType(mk.Video)).controller.player,
          same(first),
        );
        await tester.pumpWidget(
          host(
            app.VideoPlayer.url(
              streamingUrl: sample.uri.toString(),
              fileName: sample.uri.pathSegments.last,
              onError: errors.add,
            ),
          ),
        );
        await waitFor(
          tester,
          () => find.byType(mk.Video).evaluate().isNotEmpty,
        );
        final second = tester
            .widget<mk.Video>(find.byType(mk.Video))
            .controller
            .player;
        // A healthy player is reused across source changes; only a failed
        // source gets a fresh one (see VideoPlayer.didUpdateWidget).
        expect(second, same(first));
        await waitFor(tester, () => second.state.position.inMilliseconds > 500);
        expect(errors, isEmpty);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 300));
      },
    );

    testWidgets('rapid seek drags keep playback through pointer release', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: const [
            AppLocalizationsDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(
            body: app.VideoPlayer.url(
              streamingUrl: sample.uri.toString(),
              fileName: 'rapid-seek.mp4',
            ),
          ),
        ),
      );
      try {
        await waitFor(
          tester,
          () => find.byType(mk.Video).evaluate().isNotEmpty,
        );
        final controller = tester
            .widget<mk.Video>(find.byType(mk.Video))
            .controller
            .player;
        await waitFor(tester, () => controller.state.playing);
        final sliderFinder = find.byWidgetPredicate(
          (widget) => widget is Slider && widget.max > 1000,
        );
        await waitFor(tester, () => sliderFinder.evaluate().isNotEmpty);
        final bounds = tester.getRect(sliderFinder);
        final firstPoint = Offset(
          bounds.left + bounds.width * 0.3,
          bounds.center.dy,
        );
        final first = await tester.startGesture(firstPoint);
        await first.moveBy(const Offset(25, 0));
        await waitFor(tester, () => controller.state.playing);
        final heldAt = controller.state.position;
        await tester.pump(const Duration(seconds: 1));
        await waitFor(
          tester,
          () =>
              controller.state.position >
              heldAt + const Duration(milliseconds: 300),
          reason: 'Playback stopped while holding the seek thumb',
        );
        await first.up();
        // Re-grab while the first exact seek is still being acknowledged.
        // Both gestures must preserve continuous playback.
        final second = await tester.startGesture(firstPoint);
        await second.moveBy(const Offset(60, 0));
        await tester.pump(const Duration(seconds: 2));
        await second.up();
        await waitFor(tester, () => controller.state.playing);
        final releasedAt = controller.state.position;
        await waitFor(
          tester,
          () =>
              controller.state.position >
              releasedAt + const Duration(milliseconds: 300),
        );
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 300));
      }
    }, skip: !Platform.isWindows);

    testWidgets('streamed video stays visible while seeking and controls auto-hide', (
      tester,
    ) async {
      // Other suites share the sandbox, so make the held-key step deterministic.
      final preferences = UserPreferences.instance;
      final oldStep = await preferences.getVideoKeyboardSeekSeconds();
      final oldAcceleration = await preferences.getVideoSeekAcceleration();
      addTearDown(() async {
        await preferences.setVideoKeyboardSeekSeconds(oldStep);
        await preferences.setVideoSeekAcceleration(oldAcceleration);
      });
      expect(await preferences.setVideoKeyboardSeekSeconds(3), isTrue);
      expect(await preferences.setVideoSeekAcceleration(false), isTrue);
      final surfaceKey = GlobalKey();
      final errors = <String>[];
      var stage = 'mount';
      String? keyboardScenario;
      HeldSeekObservation? keyboardPreview;
      ResumedPlaybackObservation? keyboardResume;
      PlaybackPlayer? observedPlayer;
      Map<String, Object?> stateSnapshot() => {
        'stage': stage,
        'playing': observedPlayer?.state.playing,
        'completed': observedPlayer?.state.completed,
        'position': observedPlayer?.state.position.toString(),
        'duration': observedPlayer?.state.duration.toString(),
        'buffering': observedPlayer?.state.buffering,
        'width': observedPlayer?.state.width,
        'height': observedPlayer?.state.height,
        'errors': errors,
        'keyboardScenario': keyboardScenario,
        'previewPosition': keyboardPreview?.observedPosition?.toString(),
        'resumePosition': keyboardResume?.observedPosition?.toString(),
        'resumeProgress': keyboardResume?.progress.toString(),
      };
      Future<void> waitForPlayback(
        String label,
        bool Function() condition,
      ) async {
        stage = label;
        await waitFor(
          tester,
          condition,
          reason: label,
          diagnostics: () => jsonEncode(stateSnapshot()),
        );
      }

      const smbSource = String.fromEnvironment('CB_E2E_SMB_URL');
      final video = smbSource.isEmpty
          ? app.VideoPlayer.url(
              streamingUrl: sample.uri.toString(),
              fileName: 'seek-fixture.mp4',
              onError: errors.add,
            )
          : app.VideoPlayer.smb(
              smbMrl: smbSource,
              fileName: 'seek-fixture.mp4',
              onError: errors.add,
            );
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: const [
            AppLocalizationsDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('en'), Locale('vi')],
          home: Scaffold(
            body: RepaintBoundary(key: surfaceKey, child: video),
          ),
        ),
      );
      try {
        await waitForPlayback(
          'video widget mounted',
          () => find.byType(mk.Video).evaluate().isNotEmpty,
        );
        final controller = tester
            .widget<mk.Video>(find.byType(mk.Video))
            .controller
            .player;
        final playback = tester
            .widget<PlaybackVideo>(find.byType(PlaybackVideo))
            .controller
            .player;
        observedPlayer = playback;
        await waitForPlayback(
          'initial playback position',
          () => controller.state.position.inMilliseconds > 500,
        );
        Future<void> checkVisibleFrame(String label) async {
          stage = label;
          final boundary =
              surfaceKey.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          expect(
            boundary.size.width,
            greaterThan(100),
            reason: 'Video surface collapsed at $label',
          );
          expect(
            boundary.size.height,
            greaterThan(100),
            reason: 'Video surface collapsed at $label',
          );
          final image = await boundary.toImage(pixelRatio: 1);
          try {
            final pixels = (await image.toByteData())!.buffer.asUint8List();
            var visible = 0;
            var count = 0;
            // Sample only the middle half; controls and loading spinners must not
            // make a black video surface look like a successful decoded picture.
            for (var y = image.height ~/ 4; y < image.height * 3 ~/ 4; y += 7) {
              for (var x = image.width ~/ 4; x < image.width * 3 ~/ 4; x += 7) {
                final offset = (y * image.width + x) * 4;
                if (pixels[offset] + pixels[offset + 1] + pixels[offset + 2] >
                    45) {
                  visible++;
                }
                count++;
              }
            }
            expect(
              visible / count,
              greaterThan(0.1),
              reason: 'Black Flutter video surface at $label',
            );
          } finally {
            image.dispose();
          }
        }

        await tester.pump(const Duration(milliseconds: 400));
        await checkVisibleFrame('before-seek');
        await tester.pump(const Duration(seconds: 4));
        await checkVisibleFrame('controls-hidden-before-seek');
        await tester.tap(find.byKey(surfaceKey));
        await tester.pump(const Duration(milliseconds: 350));
        final sliderFinder = find.byWidgetPredicate(
          (widget) => widget is Slider && widget.max > 1000,
        );
        expect(sliderFinder, findsOneWidget);
        for (final fraction in [0.75, 0.2, 0.6]) {
          final paused = fraction == 0.2;
          if (paused) {
            await playback.pause();
            await waitFor(tester, () => !controller.state.playing);
          }
          final slider = tester.widget<Slider>(sliderFinder);
          final bounds = tester.getRect(sliderFinder);
          final start =
              bounds.left +
              24 +
              (bounds.width - 48) * slider.value / slider.max;
          final end = bounds.left + 24 + (bounds.width - 48) * fraction;
          final gesture = await tester.startGesture(
            Offset(start, bounds.center.dy),
          );
          for (var step = 1; step <= 18; step++) {
            await gesture.moveTo(
              Offset(start + (end - start) * step / 18, bounds.center.dy),
            );
            await tester.pump(const Duration(milliseconds: 25));
            if (step == 9 || step == 18) {
              // Keep the pointer down: a release-only seek must fail here.
              final requested = tester.widget<Slider>(sliderFinder).value;
              // Drag previews are keyframe seeks (exact: false), and the
              // fixture has a keyframe every 3 s, so the preview can land up
              // to one GOP from the thumb: at 0.75 the thumb asks for ~22.5 s
              // and mpv may show the 21 s keyframe. Still far tighter than
              // the distance from the pre-drag position, so a release-only
              // seek keeps failing here.
              await waitForPlayback(
                'drag-$fraction-step-$step preview position',
                () =>
                    (controller.state.position.inMilliseconds - requested)
                        .abs() <=
                    3000,
              );
              await waitForPlayback(
                'drag preview playback mode (paused=$paused)',
                () => controller.state.playing == !paused,
              );
              // Live scrubbing keeps audio/video advancing; an explicitly
              // paused video must remain at its preview frame instead.
              await tester.pump(const Duration(milliseconds: 300));
              final heldPosition = controller.state.position;
              await tester.pump(const Duration(seconds: 1));
              expect(controller.state.playing, !paused);
              if (paused) {
                expect(
                  (controller.state.position - heldPosition).inMilliseconds
                      .abs(),
                  lessThan(100),
                  reason: 'Paused video advanced while holding the seek thumb',
                );
              } else {
                await waitForPlayback(
                  'live drag playback advances',
                  () =>
                      controller.state.position >
                      heldPosition + const Duration(milliseconds: 300),
                );
              }
              await checkVisibleFrame('drag-$fraction-step-$step');
            }
          }
          await gesture.up();
          final target = controller.state.duration.inMilliseconds * fraction;
          await waitForPlayback(
            'seek-$fraction released playback/position',
            () =>
                controller.state.playing == !paused &&
                (controller.state.position.inMilliseconds - target).abs() <
                    2000 + controller.state.duration.inMilliseconds * 0.02,
          );
          await tester.pump(const Duration(milliseconds: 700));
          await checkVisibleFrame('seek-${(fraction * 100).round()}');
          expect(
            tester.widget<mk.Video>(find.byType(mk.Video)).controller.player,
            same(controller),
          );
          if (paused) {
            await playback.play();
            await waitFor(tester, () => controller.state.playing);
          }
          await tester.pump(const Duration(seconds: 4));
          await checkVisibleFrame('controls-hidden-after-seek');
          await tester.tap(find.byKey(surfaceKey));
          await tester.pump(const Duration(milliseconds: 350));
        }
        // Hold real keyboard events: previews must move before key-up, and
        // releasing must restore the state from before the hold.
        for (final scenario in [
          (key: LogicalKeyboardKey.arrowRight, paused: false, origin: 3),
          (key: LogicalKeyboardKey.arrowLeft, paused: false, origin: 20),
          (key: LogicalKeyboardKey.arrowLeft, paused: true, origin: 20),
        ]) {
          keyboardScenario =
              '${scenario.key.keyLabel}, paused=${scenario.paused}';
          keyboardPreview = null;
          keyboardResume = null;
          // Reset while paused, through the same playback wrapper as the UI.
          // In particular, a rewind from 20 s leaves a broad observation
          // window below 12 s rather than racing a brief <2 s window at zero.
          final origin = Duration(seconds: scenario.origin);
          await playback.pause();
          await playback.seek(origin);
          await waitForPlayback(
            'keyboard seek reset to ${scenario.origin} seconds (${scenario.key.keyLabel})',
            () =>
                !controller.state.completed &&
                !controller.state.playing &&
                (controller.state.position - origin).abs() <=
                    const Duration(milliseconds: 500),
          );
          if (!scenario.paused) await playback.play();
          await waitForPlayback(
            'keyboard seek playback state (${scenario.key.keyLabel}, paused=${scenario.paused})',
            () =>
                !controller.state.completed &&
                controller.state.playing == !scenario.paused,
          );
          final playerFocus = Focus.of(tester.element(find.byType(mk.Video)))
              .ancestors
              .firstWhere(
                (node) => node.canRequestFocus && node.onKeyEvent != null,
              );
          playerFocus.requestFocus();
          await tester.pump();
          expect(playerFocus.hasPrimaryFocus, isTrue);
          final observation = HeldSeekObservation(
            origin: controller.state.position,
            forward: scenario.key == LogicalKeyboardKey.arrowRight,
            paused: scenario.paused,
          );
          keyboardPreview = observation;
          final holdClock = Stopwatch()..start();
          void observe(Duration position) => observation.observe(
            position,
            playing: controller.state.playing,
            completed: controller.state.completed,
            elapsed: holdClock.elapsed,
          );
          final positions = controller.stream.position.listen(observe);
          final resumed = ResumedPlaybackObservation();
          keyboardResume = resumed;
          final releaseClock = Stopwatch();
          final resumedPositions = controller.stream.position.listen((
            position,
          ) {
            if (!releaseClock.isRunning || scenario.paused) return;
            resumed.observe(
              position,
              playing: controller.state.playing,
              completed: controller.state.completed,
              elapsed: releaseClock.elapsed,
            );
          });
          stage =
              'keyboard seek preview (${scenario.key.keyLabel}, paused=${scenario.paused})';
          Future<void>? heldFrame;
          try {
            try {
              await tester.sendKeyDownEvent(scenario.key);
              await tester.pump();
              expect(
                tester
                    .widget<FastSeekIndicator>(find.byType(FastSeekIndicator))
                    .isFastSeeking,
                isTrue,
              );
              for (var tick = 0; tick < 30 && !observation.observed; tick++) {
                await tester.sendKeyRepeatEvent(scenario.key);
                await tester.pump(const Duration(milliseconds: 100));
                observe(controller.state.position);
              }
              await waitForPlayback(
                'keyboard seek preview ($keyboardScenario)',
                () {
                  observe(controller.state.position);
                  return observation.observed;
                },
              );
              expect(controller.state.completed, isFalse);
              expect(controller.state.playing, !scenario.paused);
              // Capture the painted held frame now, but do not keep repeating
              // while reading its pixels back from the GPU.
              heldFrame = checkVisibleFrame(
                'held-arrow-${scenario.key.keyLabel}',
              );
            } finally {
              releaseClock.start();
              final release = tester.sendKeyUpEvent(scenario.key);
              if (heldFrame != null) {
                await Future.wait<void>([release, heldFrame]);
              } else {
                await release;
              }
            }
            await tester.pump();
            expect(
              tester
                  .widget<FastSeekIndicator>(find.byType(FastSeekIndicator))
                  .isFastSeeking,
              isFalse,
            );
            expect(playback.playRequested, !scenario.paused);
            if (scenario.paused) {
              await waitForPlayback(
                'keyboard seek released paused ($keyboardScenario)',
                () => !controller.state.completed && !controller.state.playing,
              );
            } else {
              await waitForPlayback(
                'keyboard seek resumed position ($keyboardScenario)',
                () => resumed.observed,
              );
            }
          } finally {
            await positions.cancel();
            await resumedPositions.cancel();
          }
        }
        expect(errors, isEmpty);
      } catch (error, stackTrace) {
        // The GitHub reporter otherwise collapses this into only the test name.
        // Keep the original assertion and stack, plus the Flutter surface rather
        // than a decoder screenshot which could hide a texture regression.
        debugPrint('Media Kit failure: ${jsonEncode(stateSnapshot())}');
        debugPrint('$error\n$stackTrace');
        try {
          final directory = Directory('build/e2e-media-kit');
          await directory.create(recursive: true);
          await File(
            '${directory.path}/streamed-seek-failure.json',
          ).writeAsString(
            const JsonEncoder.withIndent('  ').convert({
              ...stateSnapshot(),
              'error': error.toString(),
              'stackTrace': stackTrace.toString(),
            }),
          );
          await tester.pump();
          final boundary = surfaceKey.currentContext?.findRenderObject();
          if (boundary is RenderRepaintBoundary && !boundary.debugNeedsPaint) {
            final image = await boundary.toImage(pixelRatio: 1);
            try {
              final png = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              if (png != null) {
                await File(
                  '${directory.path}/streamed-seek-failure.png',
                ).writeAsBytes(png.buffer.asUint8List());
              }
            } finally {
              image.dispose();
            }
          }
        } catch (diagnosticError) {
          debugPrint(
            'Could not save Media Kit failure diagnostics: $diagnosticError',
          );
        }
        rethrow;
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 300));
      }
    }, skip: !Platform.isWindows);
  });
}
