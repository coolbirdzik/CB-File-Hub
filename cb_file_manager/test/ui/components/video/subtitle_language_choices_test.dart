import 'dart:convert';
import 'dart:io';

import 'package:cb_file_manager/config/languages/app_localizations_delegate.dart';
import 'package:cb_file_manager/config/theme_config.dart';
import 'package:cb_file_manager/design_system/cb_design_system.dart';
import 'package:cb_file_manager/models/local_ai/local_ai_advisor_model.dart';
import 'package:cb_file_manager/services/local_ai/local_ai_advisor_service.dart';
import 'package:cb_file_manager/services/local_ai/local_model_downloads.dart';
import 'package:cb_file_manager/services/local_ai/subtitle_model_catalog.dart';
import 'package:cb_file_manager/services/media/subtitle_preferences.dart';
import 'package:cb_file_manager/ui/components/video/subtitle_settings_panel.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalMaterialLocalizations, GlobalCupertinoLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late LocalAiAdvisorService models;
  late LocalModelDownloads downloads;
  late SubtitlePreferences preferences;

  Future<void> showPanel(
    WidgetTester tester, {
    bool compact = false,
    VoidCallback? onManageModels,
    Map<String, Object> initial = const {},
    Directory? documents,
  }) async {
    SharedPreferences.setMockInitialValues(initial);
    final prefs = await SharedPreferences.getInstance();
    preferences = SubtitlePreferences.shared(prefs);
    models = documents == null
        ? LocalAiAdvisorService(prefs: prefs)
        : LocalAiAdvisorService(
            prefs: prefs,
            documentsDirectoryProvider: () async => documents,
          );
    downloads = LocalModelDownloads(models);
    addTearDown(() async {
      downloads.dispose();
      await models.dispose();
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeConfig.getLightTheme(),
        locale: const Locale('vi'),
        supportedLocales: const [Locale('vi'), Locale('en')],
        localizationsDelegates: const [
          AppLocalizationsDelegate(),
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Scaffold(
          body: onManageModels == null
              ? SingleChildScrollView(
                  child: SubtitleSettingsPanel(
                    models: models,
                    downloads: downloads,
                    compact: compact,
                  ),
                )
              : Builder(
                  builder: (context) => TextButton(
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => SubtitleSettingsDialog(
                        models: models,
                        downloads: downloads,
                        preferences: preferences,
                        onManageModels: (_) => onManageModels(),
                      ),
                    ),
                    child: const Text('Open'),
                  ),
                ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    if (onManageModels != null) {
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
    }
  }

  testWidgets('Whisper speech detector selection persists across panels', (
    tester,
  ) async {
    await showPanel(tester, compact: true);
    final finder = find.byKey(const ValueKey('subtitle-vad'));
    final select = tester.widget<CbSelect<SubtitleVad>>(finder);
    expect(select.value, SubtitleVad.silero);
    expect(select.items.first.label, startsWith('#1  FireRedVAD'));
    expect(select.items[1].label, startsWith('#2  Silero'));
    expect(select.items.map((i) => i.value), SubtitleVad.available);
    expect(
      select.items.any((i) => i.value == SubtitleVad.ten),
      SubtitleVad.tenSupported,
    );
    expect(
      select.items.singleWhere((i) => i.value == SubtitleVad.fireRed).label,
      contains('97.57%'),
    );
    select.onChanged!(SubtitleVad.fireRed);
    await tester.pumpAndSettle();
    final reopened = SubtitlePreferences(preferences.prefs);
    addTearDown(reopened.dispose);
    expect(reopened.vad, SubtitleVad.fireRed);
    expect(
      tester.widget<CbSelect<SubtitleVad>>(finder).value,
      SubtitleVad.fireRed,
    );
    expect(find.textContaining('FLEURS-VAD-102'), findsOneWidget);
    expect(find.textContaining('2.69%'), findsOneWidget);
    await preferences.setSpeechModel(SubtitleModelCatalog.nemotronId);
    await tester.pumpAndSettle();
    final builtIn = tester.widget<CbSelect<SubtitleVad>>(finder);
    expect(builtIn.enabled, isFalse);
    expect(builtIn.value, isNull);
    expect(builtIn.onChanged, isNull);
    expect(find.textContaining('Nemotron tự xác định'), findsOneWidget);
    expect(find.textContaining('FLEURS-VAD-102'), findsNothing);
    await preferences.setSpeechModel('whisper/small');
    await tester.pumpAndSettle();
    expect(
      tester.widget<CbSelect<SubtitleVad>>(finder).value,
      SubtitleVad.fireRed,
    );
  });

  testWidgets('speech rankings change by language without switching models', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 560);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await showPanel(tester, onManageModels: () {});
    final selected = preferences.speechModel;
    final picker = tester.widget<CbSelect<String>>(
      find.byKey(ValueKey('subtitle-model:speech:$selected')),
    );
    final gguf = picker.items.where(
      (entry) => SubtitleModelCatalog.projectors.containsKey(entry.value),
    );
    expect(
      gguf,
      hasLength(
        SubtitleModelCatalog.availableEntries
            .where((e) => SubtitleModelCatalog.projectors.containsKey(e.id))
            .length,
      ),
    );
    for (final entry in gguf) {
      expect(entry.enabled, isTrue);
      expect(models.catalogEntryFor(entry.value), isNotNull);
    }
    final open = find.byKey(const ValueKey('subtitle-speech-ranking'));
    await tester.ensureVisible(open);
    await tester.tap(open);
    await tester.pumpAndSettle();
    for (final purpose in [
      LocalModelPurpose.speech,
      LocalModelPurpose.translation,
    ]) {
      await tester.tap(find.byKey(ValueKey('rank-group:${purpose.name}')));
      await tester.pumpAndSettle();
      for (final entry in SubtitleModelCatalog.forPurpose(purpose)) {
        final row = find.byKey(ValueKey('rank-model:${entry.id}'));
        expect(row, findsOneWidget);
        expect(
          find.descendant(
            of: row,
            matching: find.text('#${SubtitleModelCatalog.rank(entry.id)}'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: row, matching: find.textContaining('%')),
          purpose == LocalModelPurpose.speech ? findsOneWidget : findsNothing,
        );
      }
    }
    await tester.tap(find.byKey(const ValueKey('rank-group:fleurs')));
    await tester.pumpAndSettle();
    expect(find.text('2.99%'), findsOneWidget);
    expect(find.text('4.51%'), findsOneWidget);
    for (final metric in [SpeechMetric.japanese, SpeechMetric.vietnamese]) {
      final tab = find.byKey(ValueKey('speech-rank:${metric.name}'));
      await tester.ensureVisible(tab);
      await tester.tap(tab);
      await tester.pumpAndSettle();
      expect(find.text('2.99%'), findsNothing);
      expect(
        find.text(metric == SpeechMetric.japanese ? '2.28%' : '3.05%'),
        findsOneWidget,
      );
      final third = find.byKey(const ValueKey('speech-row:Qwen3-ASR · 1.7B'));
      final whisper = find.byKey(const ValueKey('speech-row:Whisper Large v3'));
      expect(
        tester.getTopLeft(third).dy < tester.getTopLeft(whisper).dy,
        metric == SpeechMetric.vietnamese,
      );
    }
    expect(preferences.speechModel, selected);
    expect(tester.takeException(), isNull);
  });

  CbSelect<String> field(WidgetTester tester, String key) =>
      tester.widget(find.byKey(ValueKey(key)));
  List<String> labels(CbSelect<String> field) =>
      field.items.map((item) => item.label).toList();
  void expectAlphabeticalEnglish(List<String> names) {
    expect(
      names,
      orderedEquals(
        [...names]..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase())),
      ),
    );
    for (final name in names) {
      expect(RegExp(r'^[A-Za-z ()-]+$').hasMatch(name), isTrue, reason: name);
    }
  }

  testWidgets(
    'audio uses the complete ASR list, in English A–Z even in Vietnamese UI',
    (tester) async {
      await showPanel(tester);
      await preferences.setSpeechModel('whisper/small');
      await tester.pumpAndSettle();
      final audio = field(tester, 'Ngôn ngữ audio:auto');
      expect(audio.items.length, 100); // Auto + all 99 Base/Small languages.
      expect(labels(audio).first, 'Tự nhận diện');
      expectAlphabeticalEnglish(labels(audio).skip(1).toList());
      expect(
        audio.items.map((item) => item.value),
        containsAll(['sv', 'cy', 'haw', 'la', 'jw', 'kn']),
      );
      expect(audio.items.map((item) => item.value), isNot(contains('ug')));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('subtitle targets stay English A–Z and independent of ASR', (
    tester,
  ) async {
    await showPanel(tester);
    final target = field(tester, 'Ngôn ngữ phụ đề:app');
    expect(labels(target).first, 'Theo ngôn ngữ ứng dụng');
    expectAlphabeticalEnglish(labels(target).skip(1).toList());
    expect(
      labels(target),
      containsAll([
        'Vietnamese',
        'Chinese (Simplified)',
        'Chinese (Traditional)',
      ]),
    );
    expect(target.items.map((item) => item.value), contains('ug'));
    expect(target.items.map((item) => item.value), isNot(contains('sv')));
  });

  testWidgets('Japanese stays selected across multilingual Whisper models', (
    tester,
  ) async {
    await showPanel(tester);
    final select = find.byKey(const ValueKey('Ngôn ngữ audio:auto'));
    await tester.ensureVisible(select);
    await tester.tap(select);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Japanese');
    await tester.pumpAndSettle();
    expect(find.text('Japanese'), findsWidgets);
    expect(find.text('English'), findsNothing);
    await tester.tap(find.text('Japanese').last);
    await tester.pumpAndSettle();
    for (final model in [
      'whisper/base',
      'whisper/small',
      'whisper/large-v3-turbo',
    ]) {
      await preferences.setSpeechModel(model);
      await tester.pumpAndSettle();
      expect(preferences.sourceLanguage, 'ja');
      expect(preferences.resolvedSourceLanguage, 'ja');
      expect(field(tester, 'Ngôn ngữ audio:ja').value, 'ja');
      expect(labels(field(tester, 'Ngôn ngữ audio:ja')), contains('Japanese'));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('subtitle language search also finds Japanese by language code', (
    tester,
  ) async {
    await showPanel(tester);
    final select = find.byKey(const ValueKey('Ngôn ngữ phụ đề:app'));
    await tester.ensureVisible(select);
    await tester.tap(select);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'ja');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Japanese').last);
    await tester.pumpAndSettle();
    expect(preferences.resolvedTarget, 'ja');
    expect(field(tester, 'Ngôn ngữ phụ đề:ja').value, 'ja');
  });

  testWidgets(
    'Turbo exposes Cantonese; switching to a 99-language model resolves to Auto',
    (tester) async {
      await showPanel(tester);
      await preferences.setSpeechModel('whisper/large-v3-turbo');
      await tester.pumpAndSettle();
      final audio = field(tester, 'Ngôn ngữ audio:auto');
      expect(audio.items.length, 101);
      expect(labels(audio), contains('Cantonese'));
      await preferences.setSource('yue');
      await tester.pumpAndSettle();
      expect(field(tester, 'Ngôn ngữ audio:yue').value, 'yue');
      await preferences.setSpeechModel('whisper/base');
      await tester.pumpAndSettle();
      expect(preferences.resolvedSourceLanguage, 'auto');
      expect(field(tester, 'Ngôn ngữ audio:auto').value, 'auto');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a Japanese-only speech model hides Auto and resolves the source to ja',
    (tester) async {
      await showPanel(tester);
      expect(preferences.sourceLanguage, 'auto');
      await preferences.setSpeechModel('whisper/kotoba-v2.0-q5_0');
      await tester.pumpAndSettle();
      expect(preferences.resolvedSourceLanguage, 'ja');
      final audio = field(tester, 'Ngôn ngữ audio:ja');
      expect(audio.value, 'ja');
      expect(labels(audio), ['Japanese']);
      // Switching back restores automatic detection of the stored 'auto'.
      await preferences.setSpeechModel('whisper/small');
      await tester.pumpAndSettle();
      expect(preferences.resolvedSourceLanguage, 'auto');
      expect(
        labels(field(tester, 'Ngôn ngữ audio:auto')).first,
        'Tự nhận diện',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('every catalog model can be selected without layout errors', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(520, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await showPanel(tester);
    for (final purpose in [
      LocalModelPurpose.speech,
      LocalModelPurpose.translation,
    ]) {
      for (final entry in SubtitleModelCatalog.forPurpose(purpose)) {
        await (purpose == LocalModelPurpose.speech
            ? preferences.setSpeechModel(entry.id)
            : preferences.setTranslationModel(entry.id));
        await tester.pumpAndSettle();
        expect(
          find.byKey(ValueKey('subtitle-model-install:${entry.id}')),
          findsOneWidget,
        );
        expect(find.text(entry.description!), findsOneWidget);
        expect(tester.takeException(), isNull, reason: entry.id);
      }
    }
  });

  testWidgets('an installed model is uninstalled inline after confirming', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(520, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final sandbox = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('subtitle-uninstall-'),
    ))!;
    addTearDown(() => tester.runAsync(() => sandbox.delete(recursive: true)));
    final artifact = File('${sandbox.path}/ggml-small.bin');
    await tester.runAsync(() => artifact.writeAsBytes([1]));
    final small = SubtitleModelCatalog.entries.firstWhere(
      (e) => e.id == 'whisper/small',
    );
    await showPanel(
      tester,
      documents: sandbox,
      initial: {
        'ai_subtitles_speech': small.id,
        'local_ai_installed_models': jsonEncode([
          InstalledLocalModel(
            catalogId: small.id,
            displayName: small.displayName,
            localPath: artifact.path,
            sizeBytes: small.sizeBytes!,
            installedAt: DateTime(2026, 11, 28),
            runtimeArtifactId: small.artifactFileName,
            purpose: LocalModelPurpose.speech,
          ).toJson(),
        ]),
      },
    );
    final uninstall = find.byKey(
      const ValueKey('subtitle-model-uninstall:whisper/small'),
    );
    final install = find.byKey(
      const ValueKey('subtitle-model-install:whisper/small'),
    );
    expect(uninstall, findsOneWidget);
    expect(install, findsNothing);

    await tester.tap(uninstall);
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('subtitle-model-uninstall-cancel')),
    );
    await tester.pumpAndSettle();
    expect(models.getManagedModels(), hasLength(1));

    await tester.tap(uninstall);
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('subtitle-model-uninstall-confirm')),
    );
    // Uninstalling deletes the file and rewrites the registry on real IO.
    for (var i = 0; i < 100 && models.getManagedModels().isNotEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
    }
    await tester.pumpAndSettle();
    expect(models.getManagedModels(), isEmpty);
    expect(await tester.runAsync(artifact.exists), isFalse);
    expect(uninstall, findsNothing);
    expect(install, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('open model menus list every model with its size and ratings', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(520, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await showPanel(tester);
    for (final (purpose, selected) in [
      (LocalModelPurpose.speech, preferences.speechModel),
      (LocalModelPurpose.translation, preferences.translationModel),
    ]) {
      await tester.tap(
        find.byKey(ValueKey('subtitle-model:${purpose.name}:$selected')),
      );
      await tester.pumpAndSettle();
      // The menu is lazy and opens near the selected model. Visit each
      // row so the check also covers options outside the initial viewport.
      final menu = tester.widget<ListView>(find.byType(ListView).last);
      final controller = menu.controller!;
      final entries = SubtitleModelCatalog.forPurpose(purpose);
      for (final (index, entry) in entries.indexed) {
        controller.jumpTo(
          (index * menu.itemExtent!).clamp(
            0.0,
            controller.position.maxScrollExtent,
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.textContaining(entry.displayName),
          findsWidgets,
          reason: entry.id,
        );
        expect(
          find.byKey(ValueKey('subtitle-model-performance-inline:${entry.id}')),
          findsOneWidget,
          reason: entry.id,
        );
        if (entry.id == 'whisper/tiny') {
          expect(find.textContaining('78 MB'), findsWidgets);
        }
      }
      if (purpose == LocalModelPurpose.translation) {
        expect(find.textContaining('78 MB'), findsNothing);
      }
      expect(tester.takeException(), isNull, reason: purpose.name);
      await tester.tapAt(const Offset(2, 2));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('subtitle file mode defaults to app-only and can be changed', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(520, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await showPanel(tester);
    String hint() => tester
        .widget<Text>(find.byKey(const ValueKey('ai-subtitle-file-mode-hint')))
        .data!;
    expect(preferences.fileMode, SubtitleFileMode.appOnly);
    expect(hint(), contains('Không tạo file nào'));
    final dropdown = find.byKey(
      const ValueKey('ai-subtitle-file-mode:appOnly'),
    );
    await tester.ensureVisible(dropdown);
    await tester.tap(dropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tự lưu vào thư mục Subs').last);
    await tester.pumpAndSettle();
    expect(preferences.fileMode, SubtitleFileMode.subsFolder);
    expect(hint(), contains('Subs/'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the compact CC panel shows core controls and folds files away', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 560);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await showPanel(tester, compact: true);

    expect(find.text('Phụ đề AI local'), findsOneWidget);
    expect(find.byKey(const ValueKey('ai-subtitles-enabled')), findsOneWidget);
    expect(field(tester, 'Ngôn ngữ audio:auto').value, 'auto');
    expect(
      find.byKey(ValueKey('subtitle-model-install:${preferences.speechModel}')),
      findsOneWidget,
    );
    final model = models.catalogEntryFor(preferences.speechModel)!;
    expect(find.text(model.description!), findsNothing);

    final files = find.text('File phụ đề');
    final fileMode = find.byKey(
      const ValueKey('ai-subtitle-file-mode:appOnly'),
    );
    expect(fileMode, findsNothing);
    await tester.ensureVisible(files);
    await tester.tap(files);
    await tester.pumpAndSettle();
    expect(fileMode, findsOneWidget);
    expect(
      find.byKey(const ValueKey('ai-subtitle-clear-cache')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('the CC dialog aligns and outlines its actions', (tester) async {
    tester.view.physicalSize = const Size(420, 560);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var opened = 0;
    await showPanel(tester, onManageModels: () => opened++);

    expect(find.byType(CbDialog), findsOneWidget);
    final title = find.text('Phụ đề AI local');
    expect(title, findsOneWidget);
    final enabled = find.byKey(const ValueKey('ai-subtitles-enabled'));
    final manage = find.byKey(const ValueKey('ai-subtitles-manage-models'));
    final close = find.widgetWithText(CbButton, 'Đóng');
    expect(tester.widget<CbButton>(manage).outlined, isTrue);
    expect(tester.widget<CbButton>(close).outlined, isTrue);
    expect(tester.getCenter(manage).dy, tester.getCenter(close).dy);

    final wasEnabled = preferences.enabled;
    await tester.tap(enabled);
    await tester.pumpAndSettle();
    expect(preferences.enabled, !wasEnabled);
    await tester.tap(manage);
    expect(opened, 1);

    final files = find.text('File phụ đề');
    await tester.ensureVisible(files);
    await tester.tap(files);
    await tester.pumpAndSettle();
    final fileHeader = find.ancestor(
      of: files,
      matching: find.byType(ListTile),
    );
    final fileMode = find.byKey(
      const ValueKey('ai-subtitle-file-mode:appOnly'),
    );
    expect(
      tester.getTopLeft(fileMode).dy - tester.getBottomLeft(fileHeader).dy,
      greaterThanOrEqualTo(CbSpacing.sm),
    );
    final fileHint = find.byKey(const ValueKey('ai-subtitle-file-mode-hint'));
    final cacheTitle = find.text('Cache phụ đề');
    expect(
      tester.getTopLeft(cacheTitle).dy - tester.getBottomLeft(fileHint).dy,
      greaterThanOrEqualTo(CbSpacing.md),
    );
    final clear = find.byKey(const ValueKey('ai-subtitle-clear-cache'));
    await tester.ensureVisible(clear);
    expect(tester.widget<CbButton>(clear).outlined, isTrue);
    expect(tester.getTopLeft(clear).dx, tester.getTopLeft(title).dx);

    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(find.byType(SubtitleSettingsDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide panels place audio and subtitle languages side by side', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await showPanel(tester);
    final source = tester.getTopLeft(
      find.byKey(const ValueKey('Ngôn ngữ audio:auto')),
    );
    final target = tester.getTopLeft(
      find.byKey(const ValueKey('Ngôn ngữ phụ đề:app')),
    );
    expect(source.dy, target.dy);
    expect(target.dx, greaterThan(source.dx));
    expect(tester.takeException(), isNull);
  });
}
