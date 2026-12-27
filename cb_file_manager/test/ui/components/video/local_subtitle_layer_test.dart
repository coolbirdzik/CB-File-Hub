import 'dart:io';

import 'package:cb_file_manager/config/languages/app_localizations_delegate.dart';
import 'package:cb_file_manager/services/local_ai/local_ai_advisor_service.dart';
import 'package:cb_file_manager/services/media/local_subtitle_session.dart';
import 'package:cb_file_manager/services/media/media_kit_playback.dart';
import 'package:cb_file_manager/services/quest/link_vr_subtitles.dart';
import 'package:cb_file_manager/ui/components/video/local_subtitle_overlay.dart';
import 'package:cb_file_manager/ui/components/video/video_player/video_player.dart';
import 'package:cb_file_manager/ui/screens/media_gallery/video_player_full_screen.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalMaterialLocalizations, GlobalCupertinoLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:media_kit/media_kit.dart' as mk;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Timeline extends mk.PlatformPlayer {
  _Timeline() : super(configuration: const mk.PlayerConfiguration()) {
    state = state.copyWith(duration: const Duration(minutes: 2));
  }
}

class _Playback extends PlaybackPlayer {
  _Playback() : super(player: mk.Player(platformPlayer: _Timeline()));
  @override
  String get subtitleSource => 'missing-subtitle-fixture.mp4';
  @override
  Future<int> subtitleAudioTrackOrdinal() async => 0;
}

Widget _app(Widget child) => MaterialApp(
  locale: const Locale('en'),
  supportedLocales: const [Locale('en')],
  localizationsDelegates: const [
    AppLocalizationsDelegate(),
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  home: Scaffold(body: child),
);

void main() {
  setUp(
    () =>
        SharedPreferences.setMockInitialValues({'ai_subtitles_enabled': true}),
  );

  testWidgets('a new file replaces the player but keeps the window models', (
    tester,
  ) async {
    Future<PlaybackSubtitleModels?> showFile(String path) async {
      await tester.pumpWidget(_app(VideoPlayerFullScreen(file: File(path))));
      await tester.pump();
      expect(find.byKey(ValueKey<String>(path)), findsOneWidget);
      return tester
          .element(find.byType(LocalSubtitleLayer))
          .read<PlaybackSubtitleModels?>();
    }

    final first = await showFile('first.mp4');
    expect(first, isNotNull);
    expect(await showFile('second.mp4'), same(first));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(await showFile('third.mp4'), isNot(same(first)));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  for (final local in [true, false]) {
    testWidgets(
      '${local ? 'local file' : 'URL'} uses the shared subtitle layer',
      (tester) async {
        final player = local
            ? VideoPlayer.file(
                file: File('subtitle-fixture.mp4'),
                autoPlay: false,
              )
            : VideoPlayer.url(
                streamingUrl: 'https://example.invalid/subtitle-fixture.mp4',
                fileName: 'subtitle-fixture.mp4',
                autoPlay: false,
              );
        await tester.pumpWidget(_app(player));
        await tester.pump();
        expect(find.byType(LocalSubtitleLayer), findsOneWidget);
        // Dispose before native media initialization. This checks the public
        // player's wiring, without launching a decoder or an E2E application.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );
  }

  testWidgets('VR takes only the matching subtitle session and returns it', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'ai_subtitles_enabled': false});
    final models = LocalAiAdvisorService(
      prefs: await SharedPreferences.getInstance(),
    );
    GetIt.I.registerSingleton<LocalAiAdvisorService>(models);
    final playback = _Playback();
    final messages = <String>[];
    final feed = LinkVrSubtitles(playback.subtitleSource, '7', messages.add);
    addTearDown(() async {
      feed.dispose();
      LinkVrSubtitles.activeSource.value = null;
      await playback.dispose();
      await models.dispose();
      await GetIt.I.reset();
    });
    await tester.pumpWidget(
      _app(
        LocalSubtitleLayer(
          player: playback,
          controlsVisible: true,
          child: const SizedBox.expand(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    LocalSubtitleScope scope() =>
        tester.widget<LocalSubtitleScope>(find.byType(LocalSubtitleScope));
    final original = scope().notifier;
    expect(original, isNotNull);
    LinkVrSubtitles.activeSource.value = 'other.mp4';
    await tester.pump();
    expect(scope().notifier, same(original));

    feed.receive('caption-clock\t7\t5000\t120000\t0\t125\t-250'.split('\t'));
    await tester.pumpAndSettle();
    expect(scope().notifier, isNull);
    expect(feed.session.value!.displayDelayMs.value, -250);
    expect(messages, ['caption\t7\toff\t']);
    feed.receive('caption-enable\t6\t1'.split('\t'));
    await tester.pump();
    expect(feed.session.value!.preferences.enabled, isFalse);
    feed.dispose();
    await tester.pumpAndSettle();
    expect(scope().notifier, isNotNull);
    expect(scope().notifier, isNot(same(original)));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('controls hide without stopping the shared AI session', (
    tester,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final models = LocalAiAdvisorService(prefs: prefs);
    GetIt.I.registerSingleton<LocalAiAdvisorService>(models);
    final playback = _Playback();
    addTearDown(() async {
      await playback.dispose();
      await models.dispose();
      await GetIt.I.reset();
    });
    Widget layer(bool controls) => _app(
      LocalSubtitleLayer(
        player: playback,
        controlsVisible: controls,
        child: Stack(
          children: [
            const Positioned.fill(child: ColoredBox(color: Colors.black)),
            if (controls)
              Align(
                alignment: Alignment.bottomCenter,
                child: LocalSubtitleControls(onSettings: () {}),
              ),
          ],
        ),
      ),
    );
    await tester.pumpWidget(layer(true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey('ai-subtitle-control')), findsOneWidget);
    final sessionOwner = tester.state(find.byType(LocalSubtitleOverlay));
    final session = tester
        .widget<LocalSubtitleScope>(find.byType(LocalSubtitleScope))
        .notifier;
    expect(session, isNotNull);
    await tester.pumpWidget(layer(false));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey('ai-subtitle-control')), findsNothing);
    expect(tester.state(find.byType(LocalSubtitleOverlay)), same(sessionOwner));
    expect(
      tester
          .widget<LocalSubtitleScope>(find.byType(LocalSubtitleScope))
          .notifier,
      same(session),
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('CC button updates the active session enabled preference', (
    tester,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final models = LocalAiAdvisorService(prefs: prefs);
    GetIt.I.registerSingleton<LocalAiAdvisorService>(models);
    final playback = _Playback();
    addTearDown(() async {
      await playback.dispose();
      await models.dispose();
      await GetIt.I.reset();
    });
    await tester.pumpWidget(
      _app(
        LocalSubtitleLayer(
          player: playback,
          controlsVisible: true,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: LocalSubtitleControls(onSettings: () {}),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final session = tester
        .widget<LocalSubtitleScope>(find.byType(LocalSubtitleScope))
        .notifier!;
    final cc = find.byKey(const ValueKey('ai-subtitle-control'));
    expect(session.preferences.enabled, isTrue);
    await tester.tap(cc);
    await tester.pump();
    expect(session.preferences.enabled, isFalse);
    expect(session.phase, SubtitlePhase.off);
    expect(prefs.getBool('ai_subtitles_enabled'), isFalse);
    expect(find.byKey(const ValueKey('ai-subtitle-status')), findsNothing);
    expect(
      find.byKey(const ValueKey('ai-subtitle-settings-control')),
      findsOneWidget,
    );
    await tester.tap(cc);
    await tester.pump();
    expect(session.preferences.enabled, isTrue);
    expect(session.phase, isNot(SubtitlePhase.off));
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
