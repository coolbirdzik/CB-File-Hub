import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cb_file_manager/config/languages/app_localizations_delegate.dart';
import 'package:cb_file_manager/models/local_ai/local_ai_advisor_model.dart';
import 'package:cb_file_manager/services/local_ai/local_ai_advisor_service.dart';
import 'package:cb_file_manager/services/local_ai/local_model_downloads.dart';
import 'package:cb_file_manager/services/media/local_subtitle_session.dart';
import 'package:cb_file_manager/services/media/media_kit_playback.dart';
import 'package:cb_file_manager/services/media/mobile_subtitle_worker.dart';
import 'package:cb_file_manager/services/media/mobile_translation_packs.dart';
import 'package:cb_file_manager/services/media/subtitle_preferences.dart';
import 'package:cb_file_manager/services/media/subtitle_services.dart';
import 'package:cb_file_manager/services/media/subtitle_srt.dart';
import 'package:cb_file_manager/ui/components/video/mobile_subtitle_sheet.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalMaterialLocalizations, GlobalCupertinoLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart' as mk;
import 'package:shared_preferences/shared_preferences.dart';

class _Timeline extends mk.PlatformPlayer {
  _Timeline() : super(configuration: const mk.PlayerConfiguration()) {
    state = state.copyWith(duration: const Duration(seconds: 5));
  }
}

class _Player extends PlaybackPlayer {
  _Player() : super(player: mk.Player(platformPlayer: _Timeline()));
  @override
  String get subtitleSource => 'content://media/external/video/media/83';
  @override
  Future<int> subtitleAudioTrackOrdinal() async => 1;
}

class _Downloads extends LocalModelDownloads {
  _Downloads(super.service);
  final active = <String, LocalModelDownload>{};

  @override
  LocalModelDownload? operator [](String catalogId) => active[catalogId];

  void report(HuggingFaceModelEntry entry, int percent) {
    active[entry.id] = LocalModelDownload(entry)
      ..totalBytes = 100
      ..downloadedBytes = percent;
    notifyListeners();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MobileSubtitleWorker.channel;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test(
    'only local files and Android provider URIs are sent to the native decoder',
    () {
      expect(MobileSubtitleWorker.accepts('/movies/clip.mp4'), isTrue);
      expect(MobileSubtitleWorker.accepts('file:///movies/clip.mp4'), isTrue);
      expect(MobileSubtitleWorker.accepts('content://media/video/1'), isTrue);
      for (final source in [
        null,
        '',
        'smb://server/video',
        'https://host/video',
      ]) {
        expect(MobileSubtitleWorker.accepts(source), isFalse);
      }
    },
  );

  test(
    'mobile defaults need no translator and unsupported desktop models are ignored',
    () async {
      SharedPreferences.setMockInitialValues({
        'ai_subtitles_speech': SubtitlePreferences.defaultSpeechModel,
      });
      final storage = await SharedPreferences.getInstance();
      final mobile = SubtitlePreferences(storage, mobile: true);
      final desktop = SubtitlePreferences(storage, mobile: false);
      addTearDown(mobile.dispose);
      addTearDown(desktop.dispose);
      expect(mobile.speechModel, 'whisper/tiny');
      expect(mobile.resolvedTarget, SubtitlePreferences.original);
      expect(mobile.needsTranslator, isFalse);
      expect(desktop.speechModel, SubtitlePreferences.defaultSpeechModel);
      expect(desktop.targetLanguage, SubtitlePreferences.followApp);
      await mobile.setTarget('vi');
      if (!Platform.isIOS) {
        expect(mobile.needsTranslator, isTrue);
        expect(mobile.translationModel, SubtitlePreferences.mobileTranslator);
        await mobile.setSource('vi');
        expect(mobile.needsTranslator, isFalse);
      }
    },
  );

  test(
    'Android keeps installed Hy-MT2 and remembers a different model while bypassed',
    () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await SharedPreferences.getInstance();
      final mobile = SubtitlePreferences(storage, mobile: true);
      addTearDown(mobile.dispose);
      await mobile.keepLegacyDefaults([
        SubtitlePreferences.legacyDefaultTranslationModel,
      ]);
      await mobile.setTarget('vi');
      expect(
        mobile.translationModel,
        SubtitlePreferences.legacyDefaultTranslationModel,
      );
      await mobile.setTranslationModel(
        SubtitlePreferences.defaultTranslationModel,
      );
      await mobile.setTarget('en');
      expect(mobile.translationModel, SubtitlePreferences.nativeTranslation);
      expect(
        mobile.selectedTranslationModel,
        SubtitlePreferences.defaultTranslationModel,
      );
      await mobile.setTarget(SubtitlePreferences.original);
      await mobile.setTranslationModel(MobileTranslationPacks.id);
      expect(mobile.translationModel, 'none');
      await mobile.setTarget('vi');
      expect(mobile.translationModel, MobileTranslationPacks.id);
      final desktop = SubtitlePreferences(storage, mobile: false);
      addTearDown(desktop.dispose);
      expect(
        desktop.translationModel,
        SubtitlePreferences.defaultTranslationModel,
      );
    },
  );

  test('language packs are shared, explicit, and removable', () async {
    final packs = MobileTranslationPacks();
    addTearDown(packs.dispose);
    final installed = <String>{};
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'languagePacks':
          return {
            'available': ['en', 'ja', 'vi'],
            'installed': installed.toList(),
          };
        case 'downloadPack':
          installed.add(call.arguments['language'] as String);
        case 'deletePack':
          installed.remove(call.arguments['language']);
        default:
          fail(call.method);
      }
      return null;
    });
    await packs.refresh();
    expect(installed, isEmpty);
    expect(MobileTranslationPacks.requiredFor('auto', 'vi'), {'vi'});
    expect(MobileTranslationPacks.requiredFor('en', 'vi'), {'vi'});
    expect(MobileTranslationPacks.requiredFor('ja', 'vi'), {'ja', 'vi'});
    await packs.change('vi', remove: false);
    expect(packs.installed, {'vi'});
    await packs.change('vi', remove: true);
    expect(packs.installed, isEmpty);
    expect(packs.errors, isEmpty);
  });

  for (final target in ['und', 'en', 'vi', 'missing']) {
    final english = target == 'en';
    final lightweight = target == 'vi' || target == 'missing';
    test(
      'mobile session translates or reports a missing language pack ($target)',
      () async {
        final dir = await Directory.systemTemp.createTemp(
          'cb-mobile-subtitles',
        );
        addTearDown(() => dir.delete(recursive: true));
        final model = await File('${dir.path}/tiny.bin').writeAsBytes([0]);
        SharedPreferences.setMockInitialValues({
          'ai_subtitles_enabled': true,
          'ai_subtitles_file_mode': SubtitleFileMode.subsFolder.name,
          if (english) 'ai_subtitles_target': 'en',
          if (lightweight) 'ai_subtitles_target': 'vi',
          'local_ai_installed_models': jsonEncode([
            InstalledLocalModel(
              catalogId: 'whisper/tiny',
              displayName: 'Tiny',
              localPath: model.path,
              sizeBytes: 1,
              installedAt: DateTime(2026),
              purpose: LocalModelPurpose.speech,
            ).toJson(),
          ]),
        });
        final storage = await SharedPreferences.getInstance();
        final prefs = SubtitlePreferences(storage, mobile: true);
        final player = _Player();
        final calls = <MethodCall>[];
        final text = english || lightweight ? 'Good morning' : 'Xin chào';
        messenger.setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          if (call.method == 'languagePacks') {
            return {
              'available': ['en', 'vi'],
              'installed': [if (target != 'missing') 'vi'],
            };
          }
          if (call.method == 'translateCue') {
            expect(call.arguments['from'], 'en');
            expect(call.arguments['to'], 'vi');
            expect(call.arguments['text'], text);
            return 'Chào buổi sáng';
          }
          if (call.method != 'transcribe') return null;
          final data = {
            'language': lightweight ? 'en' : 'vi',
            'segments': [
              {'start_ms': 500, 'end_ms': 2900, 'text': text},
            ],
          };
          // Kotlin returns UTF-8. Objective-C++ returns a dictionary.
          return english
              ? Uint8List.fromList(utf8.encode(jsonEncode(data)))
              : data;
        });
        final session = LocalSubtitleSession(
          player: player,
          preferences: prefs,
          models: LocalAiAdvisorService(prefs: storage),
          createWorker: MobileSubtitleWorker.new,
          wholeMedia: true,
        );
        addTearDown(() {
          session.dispose();
          prefs.dispose();
        });
        final finished = Completer<void>();
        void check() {
          if (!finished.isCompleted &&
              (session.progress.reachedEnd ||
                  session.phase == SubtitlePhase.failed ||
                  session.phase == SubtitlePhase.missingModels)) {
            finished.complete();
          }
        }

        session.addListener(check);
        check();
        await finished.future.timeout(const Duration(seconds: 5));
        expect(calls.any((c) => c.method == 'downloadPack'), isFalse);
        if (target == 'missing') {
          expect(session.phase, SubtitlePhase.missingModels);
          expect(session.progress.modelName, contains('Vietnamese'));
          expect(calls.any((c) => c.method == 'translateCue'), isFalse);
          return;
        }
        expect(session.progress.reachedEnd, isTrue, reason: session.error);
        expect(session.takeExportPrompt(), isTrue);
        final request = calls.singleWhere((c) => c.method == 'transcribe');
        expect(request.arguments['audio_track'], 1);
        expect(request.arguments['source'], player.subtitleSource);
        expect(request.arguments['translate'] == true, english);
        final srt = formatSrt(await session.exportCues(), bilingual: false);
        expect(srt, contains('00:00:00,500 --> 00:00:02,900'));
        expect(srt, contains(lightweight ? 'Chào buổi sáng' : text));
      },
    );
  }

  test(
    'closing a busy worker rejects its late result and releases exactly once',
    () async {
      final reply = Completer<Object>();
      final methods = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        methods.add(call.method);
        return call.method == 'transcribe' ? reply.future : null;
      });
      final worker = MobileSubtitleWorker();
      await worker.start('/tiny.bin');
      final pending = worker.request({
        'command': 'transcribe',
        'source': '/movie.mp4',
      });
      await worker.stop();
      await worker.stop();
      reply.complete({'segments': []});
      await expectLater(pending, throwsStateError);
      expect(methods, ['open', 'transcribe', 'close']);
    },
  );

  testWidgets(
    'mobile settings fit a narrow screen and expose only supported speech models',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final storage = await SharedPreferences.getInstance();
      final prefs = SubtitlePreferences(storage, mobile: true);
      final models = LocalAiAdvisorService(prefs: storage);
      final downloads = _Downloads(models);
      addTearDown(prefs.dispose);
      addTearDown(downloads.dispose);
      await tester.binding.setSurfaceSize(const Size(320, 620));
      addTearDown(() => tester.binding.setSurfaceSize(null));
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
            body: MobileSubtitleSheet(
              services: SubtitleServices(models, downloads, prefs),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Whisper Tiny'), findsOneWidget);
      expect(find.text('Download'), findsOneWidget);
      expect(find.text('Google ML Kit'), findsOneWidget);
      expect(find.text('Subtitle translation'), findsOneWidget);
      final badge = find.byKey(const ValueKey('google-translate-badge'));
      expect(badge, findsOneWidget);
      await tester.tap(find.byType(DropdownButton<String>).first);
      await tester.pumpAndSettle();
      expect(find.textContaining('Whisper Base'), findsWidgets);
      expect(find.textContaining('Large'), findsNothing);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      final translation = find.text('Google ML Kit');
      await tester.ensureVisible(translation);
      await tester.tap(translation);
      await tester.pumpAndSettle();
      final option = find.textContaining('Hy-MT2 1.8B · Q4_K_M');
      await tester.ensureVisible(option);
      await tester.pumpAndSettle();
      await tester.tap(option);
      await tester.pumpAndSettle();
      expect(
        prefs.selectedTranslationModel,
        SubtitlePreferences.legacyDefaultTranslationModel,
      );
      expect(prefs.translationModel, 'none');
      expect(badge, findsNothing);
      expect(find.text('1081 MiB'), findsOneWidget);
      expect(find.text('Download'), findsNWidgets(2));
      downloads.report(models.catalogEntryFor(prefs.speechModel)!, 35);
      downloads.report(
        models.catalogEntryFor(prefs.selectedTranslationModel)!,
        72,
      );
      await tester.pump();
      expect(find.text('35%'), findsOneWidget);
      expect(find.text('72%'), findsOneWidget);
      expect(
        tester
            .widgetList<CircularProgressIndicator>(
              find.byType(CircularProgressIndicator),
            )
            .map((ring) => ring.value),
        [.35, .72],
      );
      expect(find.text('Cancel'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'embedded controls share the settings scroll view with large Vietnamese text',
    (tester) async {
      final installed = <String>{};
      final finished = Completer<void>();
      final samples = <Map<String, double>>[
        {'vi': .42},
        {},
        {'vi': .87},
      ];
      messenger.setMockMethodCallHandler(
        MobileTranslationPacks.progressChannel,
        (call) async {
          expect(call.method, 'progress');
          expect(call.arguments['languages'], ['vi']);
          return samples.removeAt(0);
        },
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(
          MobileTranslationPacks.progressChannel,
          null,
        ),
      );
      messenger.setMockMethodCallHandler(channel, (call) async {
        switch (call.method) {
          case 'languagePacks':
            return {
              'available': ['en', 'ja', 'vi'],
              'installed': installed.toList(),
            };
          case 'downloadPack':
            await finished.future;
            installed.add(call.arguments['language'] as String);
          default:
            fail(call.method);
        }
        return null;
      });
      await MobileTranslationPacks.instance.refresh();
      SharedPreferences.setMockInitialValues({
        'ai_subtitles_enabled': true,
        'ai_subtitles_target': 'vi',
        'ai_subtitles_file_mode': SubtitleFileMode.subsFolder.name,
      });
      final storage = await SharedPreferences.getInstance();
      final prefs = SubtitlePreferences(storage, mobile: true);
      final models = LocalAiAdvisorService(prefs: storage);
      final downloads = LocalModelDownloads(models);
      addTearDown(prefs.dispose);
      addTearDown(downloads.dispose);
      await tester.binding.setSurfaceSize(const Size(320, 620));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('vi'),
          supportedLocales: const [Locale('vi')],
          localizationsDelegates: const [
            AppLocalizationsDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(
            body: MediaQuery.withClampedTextScaling(
              minScaleFactor: 1.4,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: MobileSubtitleSheet.embedded(
                  services: SubtitleServices(models, downloads, prefs),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Scrollable), findsOneWidget);
      expect(find.text('Phụ đề AI local'), findsNothing);
      expect(find.text('Whisper Tiny'), findsOneWidget);
      final controls = find.byType(DropdownButton<String>);
      expect(controls, findsNWidgets(5));
      for (final control in controls.evaluate()) {
        expect(control.size!.height, greaterThanOrEqualTo(48));
      }
      final download = find.byKey(const ValueKey('download-pack-vi'));
      await tester.ensureVisible(download);
      await tester.pumpAndSettle();
      expect(tester.getSize(download).height, greaterThanOrEqualTo(48));
      await tester.tap(download);
      await tester.pump();
      expect(find.text('0%'), findsOneWidget);
      for (final value in [42, 42, 87]) {
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump();
        expect(find.text('$value%'), findsOneWidget);
        expect(
          tester
              .widget<CircularProgressIndicator>(
                find.byType(CircularProgressIndicator),
              )
              .value,
          value / 100,
        );
      }
      finished.complete();
      await tester.pumpAndSettle();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(installed, {'vi'});
      expect(find.text('Đã cài'), findsOneWidget);
      await tester.ensureVisible(controls.last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tự lưu vào thư mục Subs'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chỉ lưu trong app'));
      await tester.pumpAndSettle();
      expect(prefs.fileMode, SubtitleFileMode.appOnly);
      expect(tester.takeException(), isNull);
    },
  );
}
