import 'dart:io';

import 'package:cb_file_manager/models/local_ai/local_ai_advisor_model.dart';
import 'package:cb_file_manager/services/local_ai/local_ai_advisor_service.dart';
import 'package:cb_file_manager/services/local_ai/local_model_notes.dart';
import 'package:cb_file_manager/services/local_ai/subtitle_model_catalog.dart';
import 'package:cb_file_manager/services/media/subtitle_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const entries = SubtitleModelCatalog.entries;

  test('FLEURS rankings are ascending by the selected error rate', () {
    for (final metric in SpeechMetric.values) {
      final rows = SpeechBenchmark.ranked(metric);
      expect(rows.map((r) => r.name).toSet(), hasLength(6));
      expect(rows.where((r) => r.catalogId != null), hasLength(4));
      expect(rows.map((r) => r.error(metric)), switch (metric) {
        SpeechMetric.average => [2.99, 4.51, 5.31, 5.75, 6.83, 11.82],
        SpeechMetric.japanese => [2.28, 4.05, 4.17, 4.61, 5.28, 8.50],
        SpeechMetric.vietnamese => [3.05, 5.54, 5.57, 6.03, 8.17, 8.68],
      });
    }
    expect(
      SpeechBenchmark.ranked(SpeechMetric.japanese)[1].name,
      contains('30B'),
    );
    expect(
      SpeechBenchmark.ranked(SpeechMetric.average)[1].name,
      contains('Nano'),
    );
  });

  test('picker and dialog use consecutive ranks with one winner per task', () {
    for (final purpose in [
      LocalModelPurpose.speech,
      LocalModelPurpose.translation,
    ]) {
      final choices = SubtitleModelCatalog.forPurpose(purpose);
      for (final (i, e) in choices.indexed) {
        expect(SubtitleModelCatalog.rank(e.id), i + 1);
        if (i > 0) {
          expect(SubtitleModelCatalog.compare(choices[i - 1], e), lessThan(0));
        }
      }
    }
  });

  test('mean error breaks quality ties only for the same evaluation', () {
    final speech = SubtitleModelCatalog.forPurpose(LocalModelPurpose.speech);
    if (speech.any((e) => SubtitleModelCatalog.projectors.containsKey(e.id))) {
      expect(
        speech.take(3).map((e) => SpeechBenchmark.originalFor(e.id)?.average),
        [2.99, 4.51, 5.31],
      );
    }
    expect(SubtitleModelCatalog.rank('absent'), isNull);
    expect(SpeechBenchmark.originalFor('whisper/large-v3-turbo'), isNull);
    expect(
      SpeechBenchmark.otherError('whisper/large-v3-turbo'),
      contains('7.30%'),
    );
  });

  test(
    'all four speech downloads include a pinned encoder and supported audio languages',
    () {
      final bundles = SubtitleModelCatalog.projectors;
      expect(bundles, hasLength(4));
      for (final e in entries.where((entry) => bundles.containsKey(entry.id))) {
        final part = bundles[e.id]!;
        expect(part.size, lessThan(e.sizeBytes!));
        expect(part.sha256, matches(RegExp(r'^[0-9a-f]{64}$')));
        expect(SubtitleModelCatalog.ggufSpeechId(e.artifactFileName), e.id);
        expect(SubtitleModelCatalog.ggufSpeechId(part.name), isNull);
        expect(SubtitleVad.fireRed.forModel(e.id), SubtitleVad.fireRed);
        expect(
          subtitleSourceLanguagesFor(e.id).keys,
          containsAll(['ja', 'vi', 'en']),
        );
        expect(
          subtitleSourceLanguagesFor(e.id),
          hasLength(e.id.contains('cohere') ? 14 : 30),
        );
      }
    },
  );

  test('specialized ASR has one input language and no automatic detection', () {
    for (final pair in const {
      'whisper/kotoba-v2.0-q5_0': 'ja',
      'whisper/phowhisper-small-q5_1': 'vi',
      'whisper/distil-large-v3.5-q5_0': 'en',
      'whisper/phowhisper-medium-q5_0': 'vi',
    }.entries) {
      expect(subtitleSourceLanguagesFor(pair.key).keys.single, pair.value);
      expect(subtitleModelDetectsLanguage(pair.key), isFalse);
      expect(localModelNotes[pair.key]?.benchmark, isNotEmpty);
    }
  });

  test('compact subtitle translator shares the official repository', () {
    final compact = entries.singleWhere(
      (e) => e.id == 'IndexTeam/Index-Translate-2B-GGUF-IQ4_XS',
    );
    final standard = entries.singleWhere(
      (e) => e.id == 'IndexTeam/Index-Translate-2B-GGUF',
    );
    expect(compact.sizeBytes, lessThan(standard.sizeBytes!));
    expect(compact.repositoryId, standard.id);
    expect(localModelNotes[compact.id]?.benchmark, contains('original model'));
  });

  test('old or unrecognized VAD settings fall back to Silero', () {
    expect(SubtitleVad.parse(null), SubtitleVad.silero);
    expect(SubtitleVad.parse('unrecognized'), SubtitleVad.silero);
    expect(SubtitleVad.parse('fireRed'), SubtitleVad.fireRed);
  });

  test('IDs are unique, path-safe and each artifact is pinned', () {
    expect(entries.map((e) => e.id).toSet().length, entries.length);
    for (final entry in entries) {
      // The ID becomes a storage folder name with '/' replaced by '_'.
      expect(entry.id, matches(RegExp(r'^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$')));
      expect(
        entry.sha256,
        matches(RegExp(r'^[0-9a-f]{64}$')),
        reason: entry.id,
      );
      expect(entry.sizeBytes, greaterThan(0), reason: entry.id);
      expect(entry.license, isNotNull, reason: entry.id);
      expect(entry.description, isNotNull, reason: entry.id);
      expect(
        entry.purpose,
        isIn([LocalModelPurpose.speech, LocalModelPurpose.translation]),
      );
      final file = entry.artifactFileName;
      expect(
        entry.purpose == LocalModelPurpose.speech &&
                entry.id != SubtitleModelCatalog.nemotronId &&
                !SubtitleModelCatalog.projectors.containsKey(entry.id)
            ? file.endsWith('.bin')
            : file.endsWith('.gguf'),
        isTrue,
        reason: entry.id,
      );
    }
  });

  test(
    'profiles cover exactly the catalog, one recommendation per purpose',
    () {
      expect(
        SubtitleModelCatalog.profiles.keys.toSet(),
        entries.map((e) => e.id).toSet(),
      );
      for (final purpose in [
        LocalModelPurpose.speech,
        LocalModelPurpose.translation,
      ]) {
        expect(
          SubtitleModelCatalog.forPurpose(
            purpose,
          ).where((e) => SubtitleModelCatalog.profiles[e.id]!.recommended),
          hasLength(1),
          reason: purpose.name,
        );
      }
    },
  );

  test('translation IDs keep the translation sampling prefix', () {
    for (final entry in SubtitleModelCatalog.forPurpose(
      LocalModelPurpose.translation,
    )) {
      expect(
        entry.id.split('/').last.toLowerCase(),
        anyOf(startsWith('hy-mt'), startsWith('index-translate')),
        reason: entry.id,
      );
    }
  });

  test(
    'preference defaults and service lookups resolve to these entries',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final preferences = SubtitlePreferences(prefs);
      addTearDown(preferences.dispose);
      final service = LocalAiAdvisorService(prefs: prefs);
      addTearDown(service.dispose);
      expect(SubtitleModelCatalog.profiles, contains(preferences.speechModel));
      expect(
        SubtitleModelCatalog.profiles,
        contains(preferences.translationModel),
      );
      for (final entry in entries) {
        // A chat catalog entry with the same ID would shadow this one.
        expect(service.catalogEntryFor(entry.id)?.purpose, entry.purpose);
      }
    },
  );

  test('every installable model lists its pros and cons', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final service = LocalAiAdvisorService(prefs: prefs);
    addTearDown(service.dispose);
    final catalog = await service.fetchModelCatalog(
      includeSubtitleModels: true,
    );
    for (final entry in [...catalog, ...entries]) {
      final notes = localModelNotes[entry.id];
      expect(notes, isNotNull, reason: entry.id);
      expect(notes!.pros, isNotEmpty, reason: entry.id);
      expect(notes.cons, isNotEmpty, reason: entry.id);
    }
  });

  test('every subtitle model rates its speed, quality and memory', () {
    for (final entry in entries) {
      final profile = SubtitleModelCatalog.profiles[entry.id];
      expect(profile, isNotNull, reason: entry.id);
      expect(profile!.speed, inInclusiveRange(1, 5), reason: entry.id);
      expect(profile.quality, inInclusiveRange(1, 5), reason: entry.id);
      expect(profile.ramGb, greaterThan(0), reason: entry.id);
    }
    // Ratings are relative within a purpose, so the extremes must be used.
    for (final purpose in [
      LocalModelPurpose.speech,
      LocalModelPurpose.translation,
    ]) {
      final profiles = [
        for (final e in entries.where((e) => e.purpose == purpose))
          SubtitleModelCatalog.profiles[e.id]!,
      ];
      expect(profiles.map((p) => p.quality), contains(5), reason: '$purpose');
      expect(profiles.map((p) => p.speed), contains(5), reason: '$purpose');
    }
  });

  test('source languages follow each speech model', () {
    expect(subtitleSourceLanguagesFor('whisper/tiny'), hasLength(99));
    expect(subtitleSourceLanguagesFor('whisper/small'), isNot(contains('yue')));
    expect(
      subtitleSourceLanguagesFor('whisper/large-v3-turbo-q5_0'),
      contains('yue'),
    );
    expect(subtitleSourceLanguagesFor('whisper/large-v3-q5_0'), hasLength(100));
    expect(subtitleSourceLanguagesFor('whisper/kotoba-v2.0-q5_0'), {
      'ja': 'Japanese',
    });
    expect(subtitleModelDetectsLanguage('whisper/kotoba-v2.0-q5_0'), isFalse);
    expect(subtitleModelDetectsLanguage('whisper/small'), isTrue);
    final nemo = subtitleSourceLanguagesFor(SubtitleModelCatalog.nemotronId);
    expect(nemo.keys, containsAll(['ja', 'vi', 'en', 'ko', 'zh']));
    expect(nemo.keys, isNot(contains('th')));
    expect(nemo.keys, isNot(contains('yue')));
    expect(
      subtitleModelDetectsLanguage(SubtitleModelCatalog.nemotronId),
      isTrue,
    );
    expect(
      SubtitleModelCatalog.forPurpose(
        LocalModelPurpose.speech,
      ).any((e) => e.id == SubtitleModelCatalog.nemotronId),
      Platform.isWindows,
    );
    expect(
      entries
          .singleWhere((e) => e.id == SubtitleModelCatalog.nemotronId)
          .description,
      contains('JA CER 11.48%'),
    );
  });
}
