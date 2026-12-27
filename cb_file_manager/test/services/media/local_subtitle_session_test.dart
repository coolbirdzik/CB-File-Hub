import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cb_file_manager/config/language_controller.dart';
import 'package:cb_file_manager/models/local_ai/local_ai_advisor_model.dart';
import 'package:cb_file_manager/services/local_ai/local_ai_advisor_service.dart';
import 'package:cb_file_manager/services/local_ai/gguf_llama_cpp_runtime.dart';
import 'package:cb_file_manager/services/media/local_subtitle_session.dart';
import 'package:cb_file_manager/services/media/media_kit_playback.dart';
import 'package:cb_file_manager/services/media/subtitle_activity.dart';
import 'package:cb_file_manager/services/media/subtitle_preferences.dart';
import 'package:cb_file_manager/services/media/subtitle_worker.dart';
import 'package:cb_file_manager/services/media/subtitle_cache.dart';
import 'package:cb_file_manager/services/media/subtitle_batch/subtitle_batch_models.dart';
import 'package:cb_file_manager/services/media/subtitle_batch/subtitle_batch_store.dart';
import 'package:cb_file_manager/services/media/subtitle_batch/subtitle_generated_metadata.dart';
import 'package:cb_file_manager/services/media/subtitle_srt.dart';
import 'package:cb_file_manager/services/media/subtitle_translation_pool.dart';
import 'package:cb_file_manager/services/local_ai/subtitle_model_catalog.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart' as mk;
import 'package:shared_preferences/shared_preferences.dart';

class _Platform extends mk.PlatformPlayer {
  _Platform() : super(configuration: const mk.PlayerConfiguration()) {
    // Generation runs to the end of the media, so a 16 s clip is two chunks.
    state = state.copyWith(duration: const Duration(seconds: 16));
  }

  Future<void> emitPosition(int ms) async {
    final position = Duration(milliseconds: ms);
    final delivered = stream.position.first;
    state = state.copyWith(position: position);
    positionController.add(position);
    await delivered;
  }
}

class _Playback extends PlaybackPlayer {
  String source = 'test.wav';
  int audioTrack = 0;
  String? cacheSource;
  @override
  String? get subtitleCacheSource => cacheSource ?? subtitleSource;
  _Playback(_Platform native)
    : super(player: mk.Player(platformPlayer: native));
  @override
  String get subtitleSource => source;
  @override
  Future<int> subtitleAudioTrackOrdinal() async => audioTrack;
}

class _Worker extends SubtitleWorker {
  int starts = 0, inputReleases = 0;
  bool failRelease = false;
  @override
  Future<void> releaseInput() async {
    inputReleases++;
    if (failRelease) throw StateError('decoder unavailable');
  }

  String language = 'en';
  String? recognizedText;
  bool uniqueText = false;
  bool stopped = false;
  final requests = <Map<String, Object?>>[];
  Completer<Map<String, dynamic>>? gate;

  /// Requests matching this wait in [held] until a test completes them.
  bool Function(Map<String, Object?> command)? holdWhen;
  final held = <Completer<Map<String, dynamic>>>[];

  /// Simulated recognition time per request.
  Duration? delay;
  Completer<void>? startGate;
  Completer<void>? stopGate;
  @override
  Future<void> start(String model) async {
    starts++;
    await startGate?.future;
  }

  @override
  Future<Map<String, dynamic>> request(Map<String, Object?> command) async {
    requests.add(command);
    if (delay != null) await Future<void>.delayed(delay!);
    if (gate != null) return gate!.future;
    if (holdWhen?.call(command) ?? false) {
      final completer = Completer<Map<String, dynamic>>();
      held.add(completer);
      return completer.future;
    }
    final start = command['start_ms']! as int;
    return {
      'language': language,
      'segments': [
        {
          'start_ms': start,
          'end_ms': start + (command['duration_ms']! as int),
          'text': uniqueText
              ? 'line $start'
              : recognizedText ?? (start == 0 ? 'hello world' : 'world again'),
        },
      ],
    };
  }

  @override
  Future<void> stop() async {
    stopped = true;
    await stopGate?.future;
  }
}

class _CountingCache extends SubtitleCache {
  _CountingCache({required super.openDatabase});
  int windows = 0;
  @override
  Future<List<LocalSubtitleCue>> readWindow(
    String key,
    int revision,
    int from,
    int to,
  ) {
    windows++;
    return super.readWindow(key, revision, from, to);
  }
}

class _PausedFinalSave extends SubtitleCache {
  _PausedFinalSave({required super.openDatabase});
  final started = Completer<void>();
  final resume = Completer<void>();

  @override
  Future<bool> save(
    String key,
    int revision,
    int start,
    int end,
    List<LocalSubtitleCue> cues,
  ) async {
    if (end == 16000) {
      started.complete();
      await resume.future;
    }
    return super.save(key, revision, start, end, cues);
  }
}

class _CountingWriter extends SubtitleSrtWriter {
  int writes = 0;
  Completer<void>? gate;
  final firstWrite = Completer<SubtitleSrtWrite>();
  _CountingWriter(super.prefs) : super(setHidden: (_, _) async {});
  @override
  Future<SubtitleSrtWrite> write({
    required String videoPath,
    required String language,
    required SubtitleFileMode mode,
    required List<int> bytes,
  }) async {
    writes++;
    await gate?.future;
    final result = await super.write(
      videoPath: videoPath,
      language: language,
      mode: mode,
      bytes: bytes,
    );
    if (!firstWrite.isCompleted) firstWrite.complete(result);
    return result;
  }
}

class _Translator extends GgufLlamaCppLocalAiChatRuntime {
  Stream<String> Function()? output;
  int preparations = 0;
  bool disposed = false;
  Completer<void>? gate;
  Completer<void>? disposeGate;
  Object? preparationError;
  @override
  Future<void> prepareModel({
    required InstalledLocalModel model,
    int contextTokens = 2048,
  }) async {
    preparations++;
    if (preparationError != null) throw preparationError!;
    await gate?.future;
  }

  @override
  Stream<String> sendDirectConversationStream({
    required InstalledLocalModel model,
    required List<Map<String, String>> messages,
    String? systemPrompt,
    int maxTokens = 4096,
  }) async* {
    if (output != null) {
      yield* output!();
    } else {
      yield 'Bản dịch';
    }
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    if (gate != null && !gate!.isCompleted) {
      gate!.completeError(StateError('disposed'));
    }
    await disposeGate?.future;
    await super.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory sandbox;
  late SharedPreferences prefs;
  late SubtitlePreferences preferences;
  late LocalAiAdvisorService models;
  late _Platform native;
  late _Playback player;
  final sessions = <LocalSubtitleSession>[];
  Database? cacheDb;
  Future<SubtitleCache> createCache() async {
    sqfliteFfiInit();
    cacheDb = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    return SubtitleCache(openDatabase: () async => cacheDb!);
  }

  setUp(() async {
    sandbox = await Directory.systemTemp.createTemp('subtitle-session-');
    final speech = File('${sandbox.path}/speech.bin');
    await speech.writeAsBytes([1]);
    final translation = File('${sandbox.path}/translation.gguf');
    await translation.writeAsBytes([1]);
    SharedPreferences.setMockInitialValues({
      'ai_subtitles_enabled': true,
      'ai_subtitles_speech': 'whisper/small',
      'ai_subtitles_translation': 'tencent/Hy-MT2-1.8B-GGUF',
      'ai_subtitles_target': 'en',
      'local_ai_installed_models': jsonEncode([
        InstalledLocalModel(
          catalogId: 'whisper/small',
          displayName: 'speech',
          localPath: speech.path,
          sizeBytes: 1,
          installedAt: DateTime(2026),
          purpose: LocalModelPurpose.speech,
        ).toJson(),
        InstalledLocalModel(
          catalogId: 'tencent/Hy-MT2-1.8B-GGUF',
          displayName: 'translation',
          localPath: translation.path,
          sizeBytes: 1,
          installedAt: DateTime(2026),
          purpose: LocalModelPurpose.translation,
        ).toJson(),
      ]),
    });
    prefs = await SharedPreferences.getInstance();
    preferences = SubtitlePreferences(prefs);
    models = LocalAiAdvisorService(
      prefs: prefs,
      documentsDirectoryProvider: () async => sandbox,
    );
    native = _Platform();
    player = _Playback(native);
  });
  tearDown(() async {
    for (final session in sessions) {
      session.dispose();
    }
    sessions.clear();
    preferences.dispose();
    await player.dispose();
    await models.dispose();
    await cacheDb?.close();
    cacheDb = null;
    await sandbox.delete(recursive: true);
  });
  Future<void> until(bool Function() condition, {int tries = 300}) async {
    for (var i = 0; i < tries && !condition(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(condition(), isTrue);
  }

  Future<void> installAlternative(
    String id,
    LocalModelPurpose purpose, {
    String? fileName,
  }) async {
    final file = File(
      '${sandbox.path}/${fileName ?? 'alternative-${purpose.name}.gguf'}',
    );
    await file.writeAsBytes([2]);
    final registry =
        jsonDecode(prefs.getString('local_ai_installed_models')!) as List;
    registry.add(
      InstalledLocalModel(
        catalogId: id,
        displayName: id,
        localPath: file.path,
        sizeBytes: 1,
        installedAt: DateTime(2026),
        purpose: purpose,
      ).toJson(),
    );
    await prefs.setString('local_ai_installed_models', jsonEncode(registry));
    await models.refreshInstalledModels();
  }

  LocalSubtitleSession session(
    SubtitleWorker Function() factory, {
    Future<String> Function(InstalledLocalModel, String, String)? translate,
    SubtitleCache? cache,
    Future<String?> Function()? fingerprint,
    GgufLlamaCppLocalAiChatRuntime Function()? runtime,
    bool continuous = true,
    bool interactive = true,
    bool wholeMedia = false,
    SubtitleTranslationPool? translationPool,
    PlaybackSubtitleModels? playbackModels,
    SubtitleSrtWriter? writer,
  }) {
    final s = LocalSubtitleSession(
      player: player,
      preferences: preferences,
      models: models,
      createWorker: factory,
      translateText: translate,
      cache: cache,
      sourceFingerprint: fingerprint ?? () async => 'movie-v1',
      // Auto mode prewarms the translator; never start a real llama-server.
      createTranslator: runtime ?? _Translator.new,
      continuous: continuous,
      interactive: interactive,
      wholeMedia: wholeMedia,
      translationPool: translationPool,
      playbackModels: playbackModels,
      srtWriter: writer,
    );
    sessions.add(s);
    return s;
  }

  group('switching files in a player window', () {
    late PlaybackSubtitleModels window;
    late _Translator translator;
    late _Worker worker;
    setUp(() async {
      window = PlaybackSubtitleModels();
      worker = _Worker();
      translator = _Translator();
      await preferences.setTarget('vi');
    });
    tearDown(() => window.dispose());

    LocalSubtitleSession open(String path) {
      player.source = path;
      return session(
        () => worker,
        runtime: () => translator,
        playbackModels: window,
      );
    }

    void close(LocalSubtitleSession current) {
      sessions.remove(current);
      current.dispose();
    }

    test(
      'in-flight audio is discarded and both models survive rapid switches',
      () async {
        worker.holdWhen = (command) => command['source'] == 'first.wav';
        final first = open('first.wav');
        await until(() => worker.held.isNotEmpty);
        close(first);
        final second = open('second.wav');
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(worker.requests, hasLength(1));
        close(second);
        final last = open('last.wav');
        final stages = <SubtitleWorkStage>[];
        last.addListener(() => stages.add(last.progress.stage));
        worker.held.single.complete({
          'language': 'en',
          'segments': [
            {'start_ms': 0, 'end_ms': 8000, 'text': 'old file'},
          ],
        });
        await until(() => last.cues.isNotEmpty);
        expect(worker.starts, 1);
        expect(worker.inputReleases, 1);
        expect(
          worker.requests.skip(1).map((r) => r['source']),
          everyElement('last.wav'),
        );
        expect(last.cues.first.original, 'hello world');
        expect(last.cues.first.text, 'Bản dịch');
        expect(translator.preparations, 1);
        expect(stages, isNot(contains(SubtitleWorkStage.loadingSpeech)));
        expect(stages, isNot(contains(SubtitleWorkStage.loadingTranslation)));
        expect(worker.stopped, isFalse);
        expect(translator.disposed, isFalse);
        close(last);
        await window.dispose();
        expect(worker.stopped, isTrue);
        expect(translator.disposed, isTrue);
      },
    );

    test('a switch during startup joins the original model loads', () async {
      worker.startGate = Completer<void>();
      translator.gate = Completer<void>();
      final first = open('first.wav');
      await until(() => worker.starts == 1);
      close(first);
      final second = open('second.wav');
      worker.startGate!.complete();
      translator.gate!.complete();
      await until(() => second.cues.isNotEmpty);
      expect(worker.starts, 1);
      expect(worker.requests.first['source'], 'second.wav');
      expect(translator.preparations, 1);
    });

    test(
      'scrubbing during cold recognition only runs the final seek',
      () async {
        native.state = native.state.copyWith(
          duration: const Duration(seconds: 90),
        );
        worker.holdWhen = (command) => command['start_ms'] == 0;
        final current = open('first.wav');
        await until(() => worker.held.isNotEmpty);
        await native.emitPosition(34000);
        await until(() => current.progress.pending == null);
        await native.emitPosition(70000);
        await Future<void>.delayed(const Duration(milliseconds: 360));
        expect(worker.requests, hasLength(1));
        worker.held.single.complete({
          'language': 'en',
          'segments': [
            {'start_ms': 0, 'end_ms': 8000, 'text': 'obsolete'},
          ],
        });
        await until(() => current.cues.isNotEmpty);
        expect(worker.starts, 1);
        expect(worker.stopped, isFalse);
        expect(worker.requests[1]['start_ms'], 69200);
        expect(current.cues.first.startMs, greaterThanOrEqualTo(69200));
        expect(translator.preparations, 1);
      },
    );

    test('a stalled seek falls back and ignores the old response', () async {
      native.state = native.state.copyWith(
        duration: const Duration(seconds: 60),
      );
      final old = worker..holdWhen = (_) => true;
      final current = open('first.wav');
      await until(() => old.held.isNotEmpty);
      worker = _Worker();
      await native.emitPosition(44000);
      await until(() => old.stopped);
      old.held.single.complete({'language': 'en', 'segments': []});
      await until(() => current.cues.isNotEmpty);
      expect(worker.starts, 1);
      expect(worker.requests.first['start_ms'], 43200);
      expect(translator.preparations, 1);
    });

    test('a failed input reset replaces only the speech worker', () async {
      final old = worker..failRelease = true;
      final first = open('first.wav');
      await until(() => first.cues.isNotEmpty);
      close(first);
      worker = _Worker();
      final second = open('second.wav');
      await until(() => second.cues.isNotEmpty);
      expect(old.stopped, isTrue);
      expect(worker.starts, 1);
      expect(translator.preparations, 1);
    });

    test('late translation tokens stay with the previous file', () async {
      final stream = StreamController<String>();
      translator.output = () => stream.stream;
      final first = open('first.wav');
      await until(() => stream.hasListener);
      close(first);
      translator.output = null;
      final second = open('second.wav');
      stream.add('obsolete');
      await stream.close();
      await until(() => second.cues.isNotEmpty);
      expect(second.cues.first.text, 'Bản dịch');
      expect(translator.preparations, 1);
      expect(translator.disposed, isFalse);
    });

    test('uninstall can release models between files', () async {
      final first = open('first.wav');
      await until(() => first.cues.isNotEmpty);
      close(first);
      await models.uninstallModel('whisper/small');
      expect(worker.stopped, isTrue);
      expect(translator.disposed, isTrue);
    });

    test('a different speech model invalidates the handoff', () async {
      await installAlternative('whisper/base', LocalModelPurpose.speech);
      final old = worker;
      final first = open('first.wav');
      await until(() => first.cues.isNotEmpty);
      close(first);
      await preferences.setSpeechModel('whisper/base');
      worker = _Worker();
      translator = _Translator();
      final second = open('second.wav');
      await until(() => second.cues.isNotEmpty);
      expect(old.stopped, isTrue);
      expect(worker.starts, 1);
    });

    test('disabling subtitles releases idle models immediately', () async {
      final first = open('first.wav');
      await until(() => first.cues.isNotEmpty);
      close(first);
      await preferences.setEnabled(false);
      open('second.wav');
      expect(worker.stopped, isTrue);
      expect(translator.disposed, isTrue);
    });
  });

  test(
    'nearby seeks reuse the cached window and a distant seek fetches cues',
    () async {
      await createCache();
      final cache = _CountingCache(openDatabase: () async => cacheDb!);
      native.state = native.state.copyWith(
        duration: const Duration(seconds: 180),
      );
      final worker = _Worker()..uniqueText = true;
      final current = session(() => worker, cache: cache);
      await until(() => current.progress.reachedEnd);
      final before = cache.windows;
      final requests = worker.requests.length;
      await native.emitPosition(4000);
      await Future<void>.delayed(const Duration(milliseconds: 330));
      await native.emitPosition(8500);
      await Future<void>.delayed(const Duration(milliseconds: 330));
      expect(cache.windows, before);
      expect(current.text, isNotEmpty);
      await native.emitPosition(148000);
      await until(() => cache.windows > before && current.text.isNotEmpty);
      expect(worker.requests, hasLength(requests));
    },
  );

  for (final detector in SubtitleVad.available.where(
    (v) => v != SubtitleVad.silero,
  )) {
    test(
      'switching to ${detector.name} restarts Whisper with a separate cache',
      () async {
        final cache = await createCache();
        final workers = <_Worker>[];
        final s = session(() {
          final worker = _Worker();
          workers.add(worker);
          return worker;
        }, cache: cache);
        await until(() => s.cues.length == 2 && s.phase == SubtitlePhase.ready);
        final key = s.generatedCacheKey!;
        expect(workers.single.requests.first['vad_engine'], 'silero');
        await preferences.setVad(detector);
        await until(
          () => workers.length == 2 && workers.last.requests.isNotEmpty,
        );
        expect(workers.first.stopped, isTrue);
        expect(workers.last.requests.first['vad_engine'], detector.name);
        expect(s.generatedCacheKey, isNotNull);
        expect(s.generatedCacheKey, isNot(key));
        final rule = SubtitleBatchRule.fromPreferences(
          preferences,
          name: 'test',
        );
        final restored = SubtitleBatchRule.fromJson(
          rule.copyWith(id: 1).toJson(),
        );
        final job = SubtitleBatchSettings.fromJson(
          restored.resolve('en').toJson(),
        );
        expect(job.vad, detector);
        final legacy = SubtitleBatchSettings.fromJson(
          job.toJson()..remove('vad'),
        );
        expect(legacy.vad, SubtitleVad.silero);
        expect(legacy.signature, isNot(job.signature));
        expect(
          rule
              .copyWith(speechModel: SubtitleModelCatalog.nemotronId)
              .resolve('en')
              .vad,
          SubtitleVad.silero,
        );
      },
    );
  }

  test(
    'overlap keeps the new portion instead of discarding the next cue',
    () async {
      final worker = _Worker();
      final s = session(() => worker);
      await until(() => s.cues.length >= 2);
      expect(s.cues[0].text, 'hello world');
      expect(s.cues[1].text, 'again');
      expect(s.cues[1].startMs, 8000);
      expect(s.cues[1].endMs, 16000);
    },
  );
  test(
    'completed captions follow position events without a polling tick',
    () async {
      final cache = await createCache();
      final generated = session(_Worker.new, cache: cache);
      await until(() => generated.progress.reachedEnd);
      sessions.remove(generated);
      generated.dispose();

      final s = session(() => throw StateError('cache miss'), cache: cache);
      await until(() => s.progress.reachedEnd);
      await native.emitPosition(7999);
      expect(s.text, 'hello world');
      await native.emitPosition(8000);
      expect(s.text, 'again');
      await native.emitPosition(16000);
      expect(s.text, isEmpty);
      await native.emitPosition(2000);
      expect(s.text, 'hello world');
    },
  );

  test(
    'display correction shifts both lines without changing generated cues',
    () async {
      await preferences.setTarget('vi');
      final worker = _Worker();
      final s = session(
        () => worker,
        translate: (_, text, _) async => 'vi $text',
      );
      await until(() => s.progress.reachedEnd);
      final requests = worker.requests.length;
      await native.emitPosition(7900);
      expect(s.original, 'hello world');
      s.displayDelayMs.value = -100;
      expect(s.original, 'again');
      expect(s.text, 'vi again');
      expect(s.progress.position.inMilliseconds, 7900);
      expect(s.cues.last.startMs, 8000);
      s.displayDelayMs.value = 100;
      expect(s.original, 'hello world');
      await native.emitPosition(8099);
      expect(s.original, 'hello world');
      await native.emitPosition(8100);
      expect(s.original, 'again');
      await native.emitPosition(0);
      expect(s.text, isEmpty);
      s.displayDelayMs.value = 0;
      expect(s.original, 'hello world');
      expect(worker.requests, hasLength(requests));
    },
  );

  test('a seek cancels native work and discards a late result', () async {
    final first = _Worker()..gate = Completer<Map<String, dynamic>>();
    final next = _Worker();
    var count = 0;
    native.state = native.state.copyWith(duration: const Duration(seconds: 66));
    final s = session(() => count++ == 0 ? first : next);
    await until(() => first.requests.isNotEmpty);
    native.state = native.state.copyWith(position: const Duration(seconds: 50));
    await until(() => first.stopped);
    first.gate!.complete({
      'language': 'en',
      'segments': [
        {'start_ms': 0, 'end_ms': 8000, 'text': 'stale'},
      ],
    });
    await until(() => next.requests.isNotEmpty && s.cues.isNotEmpty);
    expect(s.cues.any((c) => c.original == 'stale'), isFalse);
    expect(s.cues.first.startMs, greaterThanOrEqualTo(49200));
  });
  test('target changes discard an in-flight translation', () async {
    await preferences.setTarget('vi');
    final translation = Completer<String>();
    var calls = 0;
    final s = session(
      _Worker.new,
      translate: (_, text, target) {
        calls++;
        return translation.future;
      },
    );
    await until(() => calls == 1);
    await preferences.setTarget('en');
    translation.complete('old Vietnamese target');
    await until(() => s.cues.isNotEmpty);
    expect(s.cues.first.text, 'hello world');
    expect(s.cues.any((c) => c.text == 'old Vietnamese target'), isFalse);
  });
  test('changing speech model waits for the old process to unload', () async {
    await installAlternative('whisper/base', LocalModelPurpose.speech);
    final old = _Worker()
      ..gate = Completer<Map<String, dynamic>>()
      ..stopGate = Completer<void>();
    final replacement = _Worker();
    var created = 0;
    final s = session(() => created++ == 0 ? old : replacement);
    await until(() => old.requests.isNotEmpty);
    await preferences.setSpeechModel('whisper/base');
    await until(() => old.stopped);
    // The request can be cancelled before the process has released its weights.
    old.gate!.completeError(StateError('cancelled'));
    try {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(created, 1);
      expect(s.progress.stage, SubtitleWorkStage.unloadingModels);
    } finally {
      old.stopGate!.complete();
    }
    await until(() => replacement.requests.isNotEmpty && s.progress.reachedEnd);
    expect(created, 2);
  });

  test(
    'changing translation model waits for the old server to unload',
    () async {
      const alternate = 'tencent/Hy-MT2-7B-GGUF';
      await installAlternative(alternate, LocalModelPurpose.translation);
      await preferences.setTarget('vi');
      final old = _Translator()
        ..gate = Completer<void>()
        ..disposeGate = Completer<void>();
      final replacement = _Translator();
      var created = 0;
      final s = session(
        _Worker.new,
        runtime: () => created++ == 0 ? old : replacement,
      );
      await until(() => old.preparations > 0);
      await preferences.setTranslationModel(alternate);
      await until(() => old.disposed);
      try {
        await Future<void>.delayed(const Duration(milliseconds: 250));
        expect(created, 1);
        expect(s.progress.stage, SubtitleWorkStage.unloadingModels);
      } finally {
        old.disposeGate!.complete();
      }
      await until(() => replacement.preparations > 0 && s.progress.reachedEnd);
      expect(created, 2);
    },
  );
  test(
    'model management releases the worker before deleting its weights',
    () async {
      final worker = _Worker();
      final s = session(() => worker);
      await until(() => s.cues.isNotEmpty);
      await models.uninstallModel('whisper/small');
      expect(worker.stopped, isTrue);
      expect(await File('${sandbox.path}/speech.bin').exists(), isFalse);
      await until(() => s.phase == SubtitlePhase.missingModels);
    },
  );
  test('same-language captions skip translation', () async {
    var translated = false;
    final s = session(
      _Worker.new,
      translate: (_, text, target) async {
        translated = true;
        return 'translated';
      },
    );
    await until(() => s.cues.isNotEmpty);
    expect(translated, isFalse);
    expect(s.cues.first.text, 'hello world');
  });

  test(
    'Japanese audio passes ja to recognition and translates original Japanese to Vietnamese',
    () async {
      await preferences.setSource('ja');
      await preferences.setTarget('vi');
      final worker = _Worker()
        ..language = 'ja'
        ..recognizedText = 'こんにちは、世界。';
      final s = session(
        () => worker,
        translate: (_, text, target) async {
          expect(text, 'こんにちは、世界。');
          expect(target, 'vi');
          return 'Xin chào thế giới.';
        },
      );
      await until(() => s.cues.isNotEmpty);
      expect(worker.requests.first['language'], 'ja');
      expect(s.cues.first.original, 'こんにちは、世界。');
      expect(s.cues.first.text, 'Xin chào thế giới.');
    },
  );

  test('Japanese audio kept as Japanese needs no translation model', () async {
    await preferences.setSource('ja');
    await preferences.setTarget('ja');
    await File('${sandbox.path}/translation.gguf').delete();
    var translated = false;
    final worker = _Worker()
      ..language = 'ja'
      ..recognizedText = 'おはようございます。';
    final s = session(
      () => worker,
      translate: (_, text, target) async {
        translated = true;
        return 'unexpected';
      },
    );
    await until(() => s.cues.isNotEmpty);
    expect(translated, isFalse);
    expect(s.cues.first.text, 'おはようございます。');
    expect(s.phase, SubtitlePhase.ready);
  });
  test(
    'progress distinguishes model loading, recognition and completed silence',
    () async {
      final loaded = Completer<void>();
      final recognized = Completer<Map<String, dynamic>>();
      final worker = _Worker()
        ..startGate = loaded
        ..gate = recognized;
      final s = session(() => worker);
      await until(() => s.progress.modelName == 'speech');
      expect(s.progress.stage, SubtitleWorkStage.loadingSpeech);
      expect(s.progress.processedUntil, isNull);
      loaded.complete();
      await until(() => worker.requests.isNotEmpty);
      expect(s.progress.stage, SubtitleWorkStage.recognizing);
      expect(s.progress.pending!.end, const Duration(seconds: 8));
      expect(s.progress.completed, isEmpty);
      worker.gate = Completer<Map<String, dynamic>>();
      recognized.complete({'language': 'en', 'segments': []});
      await until(() => s.progress.processedUntil != null);
      expect(s.cues, isEmpty);
      expect(s.progress.processedUntil, const Duration(seconds: 8));
    },
  );
  test(
    'translated progress advances only after translation finishes',
    () async {
      await preferences.setTarget('vi');
      final translated = Completer<String>();
      final nextTranslation = Completer<String>();
      var translationCalls = 0;
      final worker = _Worker();
      final s = session(
        () => worker,
        translate: (_, text, target) => ++translationCalls == 1
            ? translated.future
            : nextTranslation.future,
      );
      await until(() => s.progress.stage == SubtitleWorkStage.translating);
      expect(s.progress.modelName, 'translation');
      expect(s.progress.processedUntil, isNull);
      expect(s.progress.pending!.start, Duration.zero);
      expect(worker.requests.length, 2); // Recognition overlaps translation.
      worker.gate = Completer<Map<String, dynamic>>();
      translated.complete('Xin chào');
      await until(() => s.progress.processedUntil != null);
      expect(s.progress.processedUntil, const Duration(seconds: 8));
      nextTranslation.complete('Đoạn tiếp theo');
    },
  );
  test(
    'a seek starts progress at that position, without a completed prefix',
    () async {
      native.state = native.state.copyWith(
        position: const Duration(seconds: 50),
        duration: const Duration(seconds: 66),
      );
      final worker = _Worker();
      final s = session(() => worker);
      await until(() => s.progress.completed.isNotEmpty);
      expect(s.progress.completed.first.start, const Duration(seconds: 50));
      expect(
        s.progress.processedUntil,
        greaterThanOrEqualTo(const Duration(seconds: 58)),
      );
      worker.gate = Completer<Map<String, dynamic>>();
      s.restart();
      expect(s.progress.completed, isEmpty);
      expect(s.progress.processedUntil, isNull);
    },
  );
  test(
    'follow-app is a persistent setting and explicit target overrides it',
    () async {
      await preferences.setTarget(SubtitlePreferences.followApp);
      await LanguageController().changeLanguage('vi');
      expect(preferences.resolvedTarget, 'vi');
      await preferences.setTarget('ja');
      await LanguageController().changeLanguage('tr');
      expect(preferences.resolvedTarget, 'ja');
      final restored = SubtitlePreferences(prefs);
      expect(restored.targetLanguage, 'ja');
      restored.dispose();
      await LanguageController().changeLanguage('en');
    },
  );
  test(
    'reopen uses saved translated cues without loading either model',
    () async {
      final cache = await createCache();
      await preferences.setTarget('vi');
      var translations = 0;
      final first = session(
        () => _Worker(),
        cache: cache,
        translate: (_, text, lang) async {
          translations++;
          return 'Xin chào';
        },
      );
      await until(
        () => first.progress.processedUntil == const Duration(seconds: 16),
      );
      expect(translations, 2);
      first.dispose();
      sessions.remove(first);
      await File('${sandbox.path}/speech.bin').delete();
      await File('${sandbox.path}/translation.gguf').delete();
      var started = 0;
      final next = session(() {
        started++;
        return _Worker();
      }, cache: cache);
      await until(() => next.progress.cacheState == SubtitleCacheState.reused);
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(started, 0);
      expect(next.cues.first.text, 'Xin chào');
      expect(next.cues.first.original, 'hello world');
      expect(next.progress.completed.single.end, const Duration(seconds: 16));
    },
  );

  test('saved cues far ahead postpone loading the models', () async {
    final cache = await createCache();
    native.state = native.state.copyWith(duration: const Duration(minutes: 4));
    final preview = session(() => _Worker(), cache: cache, continuous: false);
    await until(() => preview.progress.processedUntil != null);
    await until(() => preview.progress.phase == SubtitlePhase.ready);
    final key = preview.generatedCacheKey!;
    final savedUntil = preview.progress.processedUntil!.inMilliseconds;
    sessions.remove(preview);
    preview.dispose();
    expect(
      await cache.save(key, await cache.revision(), savedUntil, 120000, []),
      isTrue,
    );

    final worker = _Worker();
    var starts = 0, reported = 0;
    void report() => reported += SubtitleActivity.local.value;
    SubtitleActivity.local.addListener(report);
    addTearDown(() => SubtitleActivity.local.removeListener(report));
    final s = session(() {
      starts++;
      return worker;
    }, cache: cache);
    expect(s.progress.stage, SubtitleWorkStage.readingCache);
    await until(() => s.progress.phase == SubtitlePhase.ready);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(starts, 0);
    expect(reported, 0, reason: 'the batch queue must not yield');
    expect(s.cues, isNotEmpty);

    // 50 s of saved subtitles are left: load and continue after them.
    native.state = native.state.copyWith(position: const Duration(seconds: 70));
    await until(() => worker.requests.isNotEmpty);
    expect(starts, 1);
    expect(worker.requests.first['start_ms'], 120000 - 800);
  });

  test(
    'language change misses old cache and clear regenerates current version',
    () async {
      final cache = await createCache();
      var started = 0;
      final worker = _Worker();
      final s = session(
        () {
          started++;
          return worker;
        },
        cache: cache,
        translate: (_, text, lang) async => 'translated',
      );
      await until(
        () => s.progress.processedUntil == const Duration(seconds: 16),
      );
      await preferences.setTarget('vi');
      await until(
        () =>
            worker.requests.length == 4 &&
            s.progress.processedUntil == const Duration(seconds: 16),
      );
      expect((await cache.stats()).entries, 2);
      await s.regenerate();
      await until(
        () =>
            worker.requests.length == 6 &&
            s.progress.processedUntil == const Duration(seconds: 16),
      );
      expect((await cache.stats()).entries, 2);
      expect(started, 1); // Reuse loaded speech weights across target/clear.
    },
  );

  test('player reuses complete batch result with a different model', () async {
    final cache = await createCache();
    final path = '${sandbox.path}${Platform.pathSeparator}movie.mp4';
    player.cacheSource = path;
    await preferences.setSource('en');
    final batch = session(() => _Worker(), cache: cache, interactive: false);
    await until(() => batch.progress.reachedEnd);
    final key = batch.generatedCacheKey!;
    sessions.remove(batch);
    batch.dispose();
    final settings = SubtitleBatchSettings(
      speechModel: preferences.speechModel,
      sourceLanguage: preferences.resolvedSourceLanguage,
      translationModel: preferences.translationModel,
      targetLanguage: preferences.resolvedTarget,
      outputMode: SubtitleFileMode.appOnly,
    );
    final now = DateTime.now();
    final store = SubtitleBatchStore(openDatabase: () async => cacheDb!);
    await store.recordGenerated(
      SubtitleBatchJob(
        id: 1,
        path: path,
        ruleName: 'batch',
        settings: settings,
        status: SubtitleBatchStatus.done,
        createdAt: now,
        updatedAt: now,
      ),
      SubtitleGeneratedMetadata(
        settings: settings,
        generatedAt: now,
        cacheKey: key,
      ),
    );
    await installAlternative('whisper/base', LocalModelPurpose.speech);
    await preferences.setSpeechModel('whisper/base');
    // A different audio track or replaced source must not reuse the queue's
    // old generation even though its metadata is still present.
    for (final changedTrack in [true, false]) {
      player.audioTrack = changedTrack ? 1 : 0;
      final different = _Worker();
      final reopened = session(
        () => different,
        cache: cache,
        fingerprint: () async => changedTrack ? 'movie-v1' : 'movie-v2',
      );
      await until(() => reopened.progress.reachedEnd);
      expect(reopened.generatedCacheKey, isNot(key));
      expect(different.requests, isNotEmpty);
      sessions.remove(reopened);
      reopened.dispose();
    }
    final worker = _Worker();
    var starts = 0;
    final playback = session(() {
      starts++;
      return worker;
    }, cache: cache);
    await until(() => playback.progress.reachedEnd);
    expect(playback.generatedCacheKey, key);
    expect(playback.progress.cacheState, SubtitleCacheState.reused);
    expect(starts, 0);
    expect(playback.cues, isNotEmpty);
    await playback.regenerate();
    await until(
      () => playback.progress.reachedEnd && worker.requests.isNotEmpty,
    );
    expect(playback.generatedCacheKey, isNot(key));
    expect(starts, 1);
    expect(
      (await cache.read(key, 0, 16000)).ranges.single.end,
      const Duration(seconds: 16),
    );
  });

  test(
    'silent cached chunks are reused and seek does not mark a prefix complete',
    () async {
      final cache = await createCache();
      native.state = native.state.copyWith(
        position: const Duration(seconds: 50),
        duration: const Duration(seconds: 66),
      );
      final worker = _Worker()..gate = Completer<Map<String, dynamic>>();
      final first = session(() => worker, cache: cache);
      await until(() => worker.requests.isNotEmpty);
      worker.gate!.complete({'language': 'en', 'segments': []});
      await until(
        () => first.progress.processedUntil == const Duration(seconds: 66),
      );
      first.dispose();
      sessions.remove(first);
      var started = 0;
      final next = session(() {
        started++;
        return _Worker();
      }, cache: cache);
      await until(() => next.progress.cacheState == SubtitleCacheState.reused);
      expect(next.progress.completed.single.start, const Duration(seconds: 50));
      expect(next.progress.reachedEnd, isFalse);
      expect(next.cues, isEmpty);
      expect(started, 0);
    },
  );

  test(
    'clearing cache during translation rejects old work and restarts',
    () async {
      final cache = await createCache();
      await preferences.setTarget('vi');
      final pending = Completer<String>();
      var translations = 0;
      final s = session(
        () => _Worker(),
        cache: cache,
        translate: (_, text, lang) async {
          return ++translations == 1 ? pending.future : 'fresh';
        },
      );
      await until(() => translations == 1);
      await cache.clear();
      pending.complete('stale');
      await until(
        () => s.progress.processedUntil == const Duration(seconds: 16),
      );
      expect(s.cues.every((c) => c.text == 'fresh'), isTrue);
      expect((await cache.stats()).entries, 1);
    },
  );

  test(
    'audio track, source language, source version and speech model isolate cache',
    () async {
      final cache = await createCache();
      var source = 'movie-v1';
      var started = 0;
      final worker = _Worker();
      final s = session(
        () {
          started++;
          return worker;
        },
        cache: cache,
        fingerprint: () async => source,
      );
      await until(
        () => s.progress.processedUntil == const Duration(seconds: 16),
      );
      player.audioTrack = 1;
      s.restart();
      await until(
        () =>
            worker.requests.length == 4 &&
            s.progress.processedUntil == const Duration(seconds: 16),
      );
      await preferences.setSource('ja');
      await until(
        () =>
            worker.requests.length == 6 &&
            s.progress.processedUntil == const Duration(seconds: 16),
      );
      source = 'movie-replaced';
      s.restart();
      await until(
        () =>
            worker.requests.length == 8 &&
            s.progress.processedUntil == const Duration(seconds: 16),
      );
      await preferences.setSpeechModel('whisper/base');
      await until(() => s.phase == SubtitlePhase.missingModels);
      expect(s.cues, isEmpty);
      expect((await cache.stats()).entries, 4);
      expect(started, 1);
    },
  );

  test(
    'cache errors do not prevent recognition or expose unsaved results as saved',
    () async {
      final failing = SubtitleCache(
        openDatabase: () async => throw StateError('unavailable'),
      );
      final s = session(() => _Worker(), cache: failing);
      await until(
        () => s.progress.processedUntil == const Duration(seconds: 16),
      );
      expect(s.phase, SubtitlePhase.ready);
      expect(s.progress.cacheState, SubtitleCacheState.failed);
      expect(s.cues, isNotEmpty);
    },
  );

  test(
    'completed translated cues appear while the next cue is still translating',
    () async {
      await preferences.setTarget('vi');
      native.state = native.state.copyWith(
        position: const Duration(seconds: 2),
      );
      final worker = _Worker()..gate = Completer<Map<String, dynamic>>();
      worker.gate!.complete({
        'language': 'en',
        'segments': [
          {'start_ms': 1200, 'end_ms': 4000, 'text': 'first sentence'},
          {'start_ms': 4000, 'end_ms': 8000, 'text': 'second sentence'},
        ],
      });
      final pending = Completer<String>();
      var translated = 0;
      final s = session(
        () => worker,
        translate: (_, text, target) async =>
            ++translated == 1 ? 'Câu đầu tiên' : pending.future,
      );
      await until(() => translated == 2 && s.text == 'Câu đầu tiên');
      expect(s.progress.completed, isEmpty);
      expect(worker.requests.length, 2); // Exactly one recognition prefetch.
      pending.complete('Câu thứ hai');
    },
  );

  test(
    'seeking into processed media keeps cues and the loaded speech worker',
    () async {
      native.state = native.state.copyWith(
        duration: const Duration(seconds: 66),
      );
      final worker = _Worker()..uniqueText = true;
      var started = 0;
      final s = session(() {
        started++;
        return worker;
      });
      await until(() => s.progress.reachedEnd);
      await preferences.setBilingual(true);
      expect(s.cues, isNotEmpty);
      final requests = worker.requests.length;
      native.state = native.state.copyWith(
        position: const Duration(seconds: 50),
      );
      // The long 24–53.2 s chunk (requested from 23.2 s with its overlap).
      await until(() => s.text == 'line 23200');
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(worker.requests.length, requests); // Nothing is recognized twice.
      expect(s.progress.reachedEnd, isTrue);
      expect(started, 1);
      expect(worker.stopped, isFalse);
    },
  );

  test(
    'speech and translation models prepare concurrently and stay warm on a seek',
    () async {
      await preferences.setSource('ja');
      await preferences.setTarget('vi');
      native.state = native.state.copyWith(
        duration: const Duration(seconds: 66),
      );
      final speechReady = Completer<void>();
      final worker = _Worker()
        ..startGate = speechReady
        ..language = 'ja'
        ..uniqueText = true;
      final runtime = _Translator()..gate = Completer<void>();
      var created = 0;
      final s = session(
        () => worker,
        runtime: () {
          created++;
          return runtime;
        },
      );
      await until(
        () =>
            runtime.preparations == 1 &&
            s.progress.stage == SubtitleWorkStage.loadingSpeech,
      );
      expect(s.cues, isEmpty);
      runtime.gate!.complete();
      speechReady.complete();
      await until(() => s.progress.reachedEnd);
      native.state = native.state.copyWith(
        position: const Duration(seconds: 50),
      );
      await until(() => s.text == 'Bản dịch');
      expect(created, 1);
      expect(runtime.preparations, 1);
      expect(runtime.disposed, isFalse);
      expect(worker.stopped, isFalse);
    },
  );

  test(
    'failed translation preparation is discarded so retry can recover',
    () async {
      await preferences.setSource('ja');
      await preferences.setTarget('vi');
      final first = _Translator()..preparationError = StateError('load failed');
      final recovered = _Translator();
      var created = 0;
      final s = session(
        () => _Worker()..language = 'ja',
        runtime: () => created++ == 0 ? first : recovered,
      );
      await until(() => s.phase == SubtitlePhase.failed);
      expect(first.disposed, isTrue);
      s.restart();
      await until(() => s.cues.isNotEmpty);
      expect(s.cues.first.text, 'Bản dịch');
      expect(created, 2);
    },
  );

  test(
    'installing an unrelated chat model does not interrupt subtitle work',
    () async {
      final worker = _Worker();
      var created = 0;
      final s = session(() {
        created++;
        return worker;
      });
      await until(
        () => s.progress.processedUntil == const Duration(seconds: 16),
      );
      final registry =
          jsonDecode(prefs.getString('local_ai_installed_models')!) as List;
      registry.add(
        InstalledLocalModel(
          catalogId: 'chat/other',
          displayName: 'Chat',
          localPath: 'chat.gguf',
          sizeBytes: 1,
          installedAt: DateTime(2026),
        ).toJson(),
      );
      await prefs.setString('local_ai_installed_models', jsonEncode(registry));
      await models.refreshInstalledModels();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(created, 1);
      expect(worker.stopped, isFalse);
      expect(s.cues, isNotEmpty);
    },
  );

  test(
    'translation tokens are visible before completion and only final text enters cache',
    () async {
      final cache = await createCache();
      await preferences.setSource('ja');
      await preferences.setTarget('vi');
      native.state = native.state.copyWith(
        position: const Duration(seconds: 2),
      );
      final stream = StreamController<String>();
      var sends = 0;
      final runtime = _Translator()
        ..output = () =>
            sends++ == 0 ? stream.stream : Stream.value('Tiếp theo');
      final s = session(
        () => _Worker()..language = 'ja',
        runtime: () => runtime,
        cache: cache,
      );
      await until(() => stream.hasListener);
      stream.add('Xin chào');
      await until(() => s.text == 'Xin chào');
      expect(s.cues, isEmpty);
      expect(s.progress.completed, isEmpty);
      expect((await cache.stats()).entries, 0);
      stream.add(' thế giới');
      await stream.close();
      await until(() => s.cues.isNotEmpty && s.progress.completed.isNotEmpty);
      expect(s.cues.first.text, 'Xin chào thế giới');
      expect((await cache.stats()).entries, 1);
    },
  );

  test(
    'generation continues while paused until the end of the media',
    () async {
      native.state = native.state.copyWith(
        duration: const Duration(seconds: 66),
      );
      expect(native.state.playing, isFalse);
      final worker = _Worker();
      final s = session(() => worker);
      await until(() => s.progress.reachedEnd);
      expect(player.state.position, Duration.zero);
      expect(s.progress.processedUntil, const Duration(seconds: 66));
      // Three 8 s chunks, then long chunks once 20 s are ready ahead.
      expect(worker.requests.length, 5);
      expect(worker.requests.map((r) => r['duration_ms']), [
        8000,
        8800,
        8800,
        30000,
        13600,
      ]);
      expect(s.phase, SubtitlePhase.ready);
    },
  );

  test(
    'a warm seek abandons the old chunk without unloading either model',
    () async {
      await preferences.setSource('ja');
      await preferences.setTarget('vi');
      native.state = native.state.copyWith(
        duration: const Duration(seconds: 66),
      );
      final stream = StreamController<String>();
      var sends = 0;
      final runtime = _Translator()
        ..output = () => sends++ == 0 ? stream.stream : Stream.value('Mới');
      final worker = _Worker()..language = 'ja';
      var created = 0;
      final s = session(() {
        created++;
        return worker;
      }, runtime: () => runtime);
      await until(() => stream.hasListener);
      stream.add('Cũ');
      await until(() => s.text == 'Cũ');
      native.state = native.state.copyWith(
        position: const Duration(seconds: 40),
      );
      await until(() => s.progress.pending == null);
      stream.add(' nữa'); // The abandoned loop sees the seek and cancels.
      await until(() => !stream.hasListener);
      await until(
        () => s.progress.processedUntil == const Duration(seconds: 66),
      );
      expect(s.progress.completed.first.start, const Duration(seconds: 40));
      expect(s.cues.where((c) => c.startMs < 8000), isEmpty);
      expect(s.cues.every((c) => c.text == 'Mới'), isTrue);
      expect(worker.stopped, isFalse);
      expect(created, 1);
      expect(runtime.preparations, 1);
      expect(runtime.disposed, isFalse);
      await stream.close();
    },
  );

  test(
    'without a cache, generating far ahead keeps the cues at the playhead',
    () async {
      // More cues than the old 256-cue cap, generated while paused at 0
      // (mostly 29.2 s chunks, one cue each).
      native.state = native.state.copyWith(
        duration: const Duration(minutes: 130),
      );
      final worker = _Worker()..uniqueText = true;
      final s = session(() => worker);
      await until(() => s.progress.reachedEnd, tries: 1500);
      expect(s.cues.length, greaterThan(256));
      expect(s.cues.first.startMs, 0);
      await until(() => s.text == 'line 0');
    },
  );

  test('Auto source prewarms the translator beside the speech model', () async {
    await preferences.setTarget('vi');
    expect(preferences.resolvedSourceLanguage, 'auto');
    final speechReady = Completer<void>();
    final runtime = _Translator();
    final s = session(
      () => _Worker()
        ..startGate = speechReady
        ..language = 'ja',
      runtime: () => runtime,
    );
    await until(
      () =>
          runtime.preparations == 1 &&
          s.progress.stage == SubtitleWorkStage.loadingSpeech,
    );
    speechReady.complete();
    await until(() => s.text == 'Bản dịch');
    expect(runtime.preparations, 1);
  });

  test('a compact preview stays within its runway while paused', () async {
    native.state = native.state.copyWith(duration: const Duration(minutes: 2));
    final worker = _Worker();
    final s = session(() => worker, continuous: false);
    await until(() => s.progress.processedUntil == const Duration(seconds: 32));
    await Future<void>.delayed(const Duration(milliseconds: 300));
    // 0–8 … 24–32 s: the next chunk would start beyond 30 s of runway.
    expect(s.progress.processedUntil, const Duration(seconds: 32));
    expect(worker.requests.length, 4);
    expect(s.phase, SubtitlePhase.ready);
  });

  test(
    'a seek waits for measured recognition that is quicker than a reload',
    () async {
      native.state = native.state.copyWith(
        duration: const Duration(seconds: 66),
      );
      final loaded = Completer<void>();
      final first = Completer<Map<String, dynamic>>();
      final worker = _Worker()
        ..startGate = loaded
        ..gate = first;
      var started = 0;
      final s = session(() {
        started++;
        return worker;
      });
      await until(() => s.progress.stage == SubtitleWorkStage.loadingSpeech);
      await Future<void>.delayed(const Duration(milliseconds: 400));
      loaded.complete(); // Measured load ≈ 400 ms.
      await until(() => worker.requests.isNotEmpty);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      final prefetch = Completer<Map<String, dynamic>>();
      worker.gate = prefetch;
      first.complete({'language': 'en', 'segments': []}); // ≈ 80 ms.
      await until(() => worker.requests.length == 2);
      native.state = native.state.copyWith(
        position: const Duration(seconds: 40),
      );
      await until(() => s.progress.pending == null);
      expect(worker.stopped, isFalse);
      worker.gate = null;
      prefetch.complete({
        'language': 'en',
        'segments': [
          {'start_ms': 8000, 'end_ms': 16000, 'text': 'stale prefetch'},
        ],
      });
      await until(
        () => s.progress.processedUntil == const Duration(seconds: 66),
      );
      expect(s.cues.any((c) => c.original == 'stale prefetch'), isFalse);
      expect(s.progress.completed.last.start, const Duration(seconds: 40));
      expect(started, 1);
      expect(worker.stopped, isFalse);
    },
  );

  test(
    'cached far-ahead chunks still trim overlap with the previous cue',
    () async {
      final cache = await createCache();
      native.state = native.state.copyWith(
        duration: const Duration(minutes: 4),
      );
      final worker = _Worker()..uniqueText = true;
      final s = session(() => worker, cache: cache);
      await until(() => s.progress.reachedEnd, tries: 1000);
      native.state = native.state.copyWith(
        position: const Duration(seconds: 200),
      );
      await until(
        () => s.cues.any((c) => c.startMs >= 192000 && c.startMs < 208000),
      );
      final cues = s.cues;
      for (var i = 1; i < cues.length; i++) {
        expect(
          cues[i].startMs,
          greaterThanOrEqualTo(cues[i - 1].endMs),
          reason: '${cues[i - 1].startMs} -> ${cues[i].startMs}',
        );
      }
    },
  );

  test(
    'a seek within finished media keeps the chunk being generated',
    () async {
      await preferences.setSource('ja');
      await preferences.setTarget('vi');
      native.state = native.state.copyWith(
        duration: const Duration(seconds: 66),
      );
      final held = StreamController<String>();
      var sends = 0;
      final runtime = _Translator()
        ..output = () => sends++ == 3 ? held.stream : Stream.value('Dịch');
      final worker = _Worker()
        ..language = 'ja'
        ..uniqueText = true;
      final s = session(() => worker, runtime: () => runtime);
      await until(
        () => held.hasListener,
      ); // Translating the long 24–53.2 s chunk.
      native.state = native.state.copyWith(
        position: const Duration(seconds: 10),
      );
      await Future<void>.delayed(const Duration(milliseconds: 400));
      expect(held.hasListener, isTrue);
      held.add('Giữ');
      await held.close();
      await until(() => s.progress.reachedEnd);
      expect(worker.requests.length, 5); // No chunk was recognized twice.
      expect(s.cues.any((c) => c.text == 'Giữ'), isTrue);
      expect(worker.stopped, isFalse);
    },
  );

  test('a seek after a failure retries the pipeline', () async {
    await preferences.setSource('ja');
    await preferences.setTarget('vi');
    native.state = native.state.copyWith(duration: const Duration(seconds: 66));
    final first = _Translator()..preparationError = StateError('load failed');
    var created = 0;
    final s = session(
      () => _Worker()..language = 'ja',
      runtime: () => created++ == 0 ? first : _Translator(),
    );
    await until(() => s.phase == SubtitlePhase.failed);
    native.state = native.state.copyWith(position: const Duration(seconds: 40));
    await until(() => s.text == 'Bản dịch');
    expect(created, 2);
  });

  group('subtitle files', () {
    late String video;
    late _CountingWriter writer;
    setUp(() async {
      video = '${sandbox.path}${Platform.pathSeparator}movie.mkv';
      await File(video).writeAsBytes([7]);
      player.cacheSource = video;
      writer = _CountingWriter(prefs);
    });
    String subsFile() =>
        '${sandbox.path}${Platform.pathSeparator}Subs${Platform.pathSeparator}movie.en.srt';

    test('Subs mode backfills before the playhead and writes once', () async {
      await preferences.setFileMode(SubtitleFileMode.subsFolder);
      native.state = native.state.copyWith(
        position: const Duration(seconds: 50),
        duration: const Duration(seconds: 66),
      );
      final worker = _Worker()..uniqueText = true;
      final s = session(() => worker, writer: writer);
      await until(() => s.progress.reachedEnd && writer.writes == 1);
      expect(s.progress.completed.single.start, Duration.zero);
      await until(() => File(subsFile()).existsSync());
      final srt = await File(subsFile()).readAsString();
      expect(srt, contains('line 0'));
      expect(srt, contains('line 49200'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(writer.writes, 1);
      expect(await File(video).readAsBytes(), [7]);
    });

    test(
      'automatic SRT finishes before 100% and reopening only reads cache',
      () async {
        final cache = await createCache();
        await preferences.setFileMode(SubtitleFileMode.subsFolder);
        writer.gate = Completer<void>();
        final s = session(_Worker.new, cache: cache, writer: writer);
        await until(() => writer.writes == 1);
        expect(s.progress.reachedEnd, isFalse);
        expect(File(subsFile()).existsSync(), isFalse);
        writer.gate!.complete();
        await until(() => s.progress.reachedEnd);
        expect(s.takeExportNotice()?.path, subsFile());
        expect(await File(subsFile()).readAsString(), contains('again'));
        sessions.remove(s);
        s.dispose();

        final reopened = session(
          () => throw StateError('expected saved subtitles'),
          cache: cache,
          writer: writer,
        );
        await until(() => reopened.progress.reachedEnd);
        await Future<void>.delayed(const Duration(milliseconds: 150));
        expect(writer.writes, 1);
        expect(reopened.takeExportNotice(), isNull);
      },
    );

    test('closing on the completion notification finds the full SRT', () async {
      final cache = await createCache();
      await preferences.setFileMode(SubtitleFileMode.subsFolder);
      final s = session(_Worker.new, cache: cache, writer: writer);
      final closed = Completer<bool>();
      s.addListener(() {
        if (s.progress.reachedEnd && !closed.isCompleted) {
          closed.complete(File(subsFile()).existsSync());
        }
      });
      expect(await closed.future.timeout(const Duration(seconds: 3)), isTrue);
      sessions.remove(s);
      s.dispose();
      expect(await File(subsFile()).readAsString(), contains('again'));
    });

    test(
      'closing during the last cache commit still writes the complete SRT',
      () async {
        await createCache();
        final cache = _PausedFinalSave(openDatabase: () async => cacheDb!);
        await preferences.setFileMode(SubtitleFileMode.subsFolder);
        final s = session(_Worker.new, cache: cache, writer: writer);
        await cache.started.future.timeout(const Duration(seconds: 3));
        sessions.remove(s);
        s.dispose();
        native.state = native.state.copyWith(duration: Duration.zero);
        player.cacheSource = 'next.mkv';
        cache.resume.complete();
        final result = await writer.firstWrite.future.timeout(
          const Duration(seconds: 3),
        );
        expect(result.path, subsFile());
        expect(writer.writes, 1);
        expect(await File(subsFile()).readAsString(), contains('again'));
      },
    );

    test('an automatic write failure is reported with completion', () async {
      await preferences.setFileMode(SubtitleFileMode.subsFolder);
      player.cacheSource =
          '${sandbox.path}${Platform.pathSeparator}missing.mkv';
      final s = session(_Worker.new, writer: writer);
      await until(() => s.progress.reachedEnd);
      expect(s.takeExportNotice()?.error, isA<FileSystemException>());
      expect(writer.writes, 1);
      expect(s.takeExportNotice(), isNull);
    });

    test('ask mode prompts once and writes nothing by itself', () async {
      await preferences.setFileMode(SubtitleFileMode.askWhenDone);
      final s = session(_Worker.new, writer: writer);
      var prompts = 0;
      s.addListener(() {
        if (s.takeExportPrompt()) prompts++;
      });
      await until(() => prompts == 1);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(prompts, 1);
      expect(writer.writes, 0);
      expect(await s.exportCues(), isNotEmpty);
    });

    test('a finished short clip in the preview never writes a file', () async {
      await preferences.setFileMode(SubtitleFileMode.subsFolder);
      final s = session(_Worker.new, writer: writer, continuous: false);
      await until(() => s.progress.reachedEnd);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(writer.writes, 0);
      expect(File(subsFile()).existsSync(), isFalse);
    });

    test('app-only mode writes nothing until a file mode is chosen', () async {
      final s = session(_Worker.new, writer: writer);
      await until(() => s.progress.reachedEnd);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(writer.writes, 0);
      await preferences.setFileMode(SubtitleFileMode.subsFolder);
      SubtitleExportNotice? notice;
      await until(() => (notice ??= s.takeExportNotice()) != null);
      expect(notice!.path, subsFile());
      expect(File(subsFile()).existsSync(), isTrue);
    });

    test('remote sources report once that files need a local video', () async {
      player.cacheSource = 'http://127.0.0.1:9/movie.mkv';
      await preferences.setFileMode(SubtitleFileMode.subsFolder);
      final s = session(_Worker.new, writer: writer);
      await until(() => s.progress.reachedEnd);
      SubtitleExportNotice? notice;
      await until(() => (notice ??= s.takeExportNotice()) != null);
      expect(notice!.localOnly, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(s.takeExportNotice(), isNull); // Reported once.
      expect(writer.writes, 0);
    });
  });

  test('closing the player stops the worker and the translator', () async {
    await preferences.setSource('ja');
    await preferences.setTarget('vi');
    final worker = _Worker()..language = 'ja';
    final runtime = _Translator();
    final s = session(() => worker, runtime: () => runtime);
    await until(() => s.cues.isNotEmpty);
    s.dispose();
    sessions.remove(s);
    expect(worker.stopped, isTrue);
    expect(runtime.disposed, isTrue);
  });

  group('chunk lengths', () {
    List<Object?> durations(_Worker worker) =>
        worker.requests.map((r) => r['duration_ms']).toList();

    test('GGUF queue prepares one more chunk and commits in order', () async {
      const id = 'ggml-org/cohere-transcribe-2.0-nano-GGUF';
      await installAlternative(id, LocalModelPurpose.speech);
      await preferences.setSpeechModel(id);
      native.state = native.state.copyWith(
        duration: const Duration(seconds: 32),
      );
      final worker = _Worker()..holdWhen = (_) => true;
      final s = session(() => worker, interactive: false, wholeMedia: true);
      await until(() => worker.held.length >= 2);
      expect(durations(worker), [8000, 8800]);
      worker.holdWhen = null;
      worker.held[1].complete({
        'language': 'en',
        'segments': [
          {'start_ms': 8000, 'end_ms': 15000, 'text': 'second'},
        ],
      });
      await Future<void>.delayed(Duration.zero);
      expect(s.progress.completed, isEmpty);
      worker.held.first.complete({
        'language': 'en',
        'segments': [
          {'start_ms': 0, 'end_ms': 7000, 'text': 'first'},
        ],
      });
      await until(() => s.progress.reachedEnd);
      expect(worker.requests.map((r) => r['start_ms']), [
        0,
        7200,
        15200,
        23200,
      ]);
      expect(s.cues.take(2).map((c) => c.original), ['first', 'second']);
    });

    test('batch jobs use long chunks from the first request', () async {
      native.state = native.state.copyWith(
        duration: const Duration(seconds: 70),
      );
      final worker = _Worker()..uniqueText = true;
      final s = session(() => worker, interactive: false, wholeMedia: true);
      await until(() => s.progress.reachedEnd);
      // 29.2 s plus the 800 ms overlap fills Whisper's 30 s window exactly.
      expect(durations(worker), [29200, 30000, 12400]);
      expect(worker.requests.every((r) => r['batch'] == true), isTrue);
      expect(worker.requests.map((r) => r['language_reuse_ms']).toSet(), {
        LocalSubtitleSession.batchLanguageReuseMs,
      });
    });

    test('slow short chunks switch a watched video to long ones', () async {
      // Stand-in for Turbo on a CPU (about 1.6 s per media second): scale the
      // threshold instead of waiting real seconds per chunk.
      final threshold = LocalSubtitleSession.slowShortChunkRate;
      LocalSubtitleSession.slowShortChunkRate = .001;
      addTearDown(() => LocalSubtitleSession.slowShortChunkRate = threshold);
      native.state = native.state.copyWith(
        duration: const Duration(minutes: 2),
      );
      final worker = _Worker()
        ..uniqueText = true
        ..delay = const Duration(milliseconds: 40);
      session(() => worker);
      await until(() => worker.requests.length >= 2);
      expect(player.state.position, Duration.zero); // Runway is only 8 s.
      expect(durations(worker).take(2), [8000, 30000]);
      expect(worker.requests.any((r) => r.containsKey('batch')), isFalse);
    });

    test('previews keep short chunks inside their runway', () async {
      native.state = native.state.copyWith(
        duration: const Duration(minutes: 2),
      );
      final worker = _Worker()..uniqueText = true;
      session(() => worker, continuous: false);
      await until(() => worker.requests.length >= 3);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(durations(worker).every((d) => (d! as int) <= 8800), isTrue);
    });

    test('NeMo keeps short chunks: one segment per request', () async {
      await installAlternative(
        SubtitleModelCatalog.nemotronId,
        LocalModelPurpose.speech,
        fileName: SubtitleModelCatalog.nemotronArtifact,
      );
      await preferences.setSpeechModel(SubtitleModelCatalog.nemotronId);
      native.state = native.state.copyWith(
        duration: const Duration(seconds: 40),
      );
      final worker = _Worker()..uniqueText = true;
      final s = session(() => worker, interactive: false, wholeMedia: true);
      await until(() => s.progress.reachedEnd);
      expect(durations(worker).every((d) => (d! as int) <= 8800), isTrue);
    });

    test('a watched video returns to short chunks after a seek', () async {
      native.state = native.state.copyWith(
        duration: const Duration(minutes: 3),
      );
      // Stop at the first long chunk so the seek lands in unprocessed media.
      final worker = _Worker()
        ..uniqueText = true
        ..holdWhen = (command) => command['start_ms'] == 23200;
      session(() => worker);
      await until(() => worker.held.isNotEmpty);
      expect(durations(worker), [8000, 8800, 8800, 30000]);
      native.state = native.state.copyWith(
        position: const Duration(seconds: 120),
      );
      // The abandoned request still answers (native work is serial).
      await Future<void>.delayed(const Duration(milliseconds: 50));
      worker.held.single.complete({'language': 'en', 'segments': []});
      await until(() => worker.requests.any((r) => r['start_ms'] == 119200));
      final afterSeek = worker.requests.firstWhere(
        (r) => r['start_ms'] == 119200,
      );
      expect(afterSeek['duration_ms'], 8800);
    });

    test(
      'a prefetched request keeps its length when the playhead moves',
      () async {
        await preferences.setSource('ja');
        await preferences.setTarget('vi');
        native.state = native.state.copyWith(
          duration: const Duration(seconds: 60),
        );
        final worker = _Worker()
          ..language = 'ja'
          ..uniqueText = true;
        final held = Completer<String>();
        final s = session(
          () => worker,
          // The 16–24 s chunk translates while its long successor is
          // already prefetched.
          translate: (_, text, target) =>
              text == 'line 15200' ? held.future : Future.value('dịch'),
        );
        await until(() => worker.requests.length == 4);
        expect(worker.requests[3]['duration_ms'], 30000);
        // At 5 s the runway for 24 s is under 20 s, which would now choose a
        // short chunk; the prefetched long request must still be used.
        native.state = native.state.copyWith(
          position: const Duration(seconds: 5),
        );
        await Future<void>.delayed(const Duration(milliseconds: 150));
        held.complete('dịch');
        await until(() => s.progress.reachedEnd);
        final starts = worker.requests.map((r) => r['start_ms']).toList();
        expect(starts, [0, 7200, 15200, 23200, 52400]); // Nothing twice.
      },
    );
  });

  group('batch translation', () {
    test(
      'exact repeats share work while keeping every cue and timestamp',
      () async {
        await preferences.setSource('ja');
        await preferences.setTarget('vi');
        final worker = _Worker()
          ..language = 'ja'
          ..gate = Completer<Map<String, dynamic>>();
        final calls = <String>[];
        final gate = Completer<String>();
        final s = session(
          () => worker,
          interactive: false,
          wholeMedia: true,
          translationPool: SubtitleTranslationPool(slots: 4),
          translate: (_, text, target) async {
            calls.add(text);
            return text == 'Yes' ? gate.future : 'other';
          },
        );
        await until(() => worker.requests.isNotEmpty);
        worker.gate!.complete({
          'language': 'ja',
          'segments': [
            for (final (i, text) in [
              'Yes',
              'Yes',
              'yes',
              'Yes!',
              'Yes',
            ].indexed)
              {'start_ms': i * 3000, 'end_ms': i * 3000 + 2000, 'text': text},
          ],
        });
        await until(() => calls.contains('Yes!'));
        expect(s.cues, isEmpty);
        gate.complete('same');
        await until(() => s.progress.reachedEnd);
        expect(calls, ['Yes', 'yes', 'Yes!']);
        expect(s.cues.map((c) => c.startMs), [0, 3000, 6000, 9000, 12000]);
        expect(s.cues.map((c) => c.text), [
          'same',
          'same',
          'other',
          'other',
          'same',
        ]);
        s.restart();
        await until(() => s.progress.reachedEnd && calls.length >= 6);
        expect(calls.length, 6);
      },
    );

    test(
      'one video uses a spare slot but commits only in media order',
      () async {
        await preferences.setSource('ja');
        await preferences.setTarget('vi');
        native.state = native.state.copyWith(
          duration: const Duration(seconds: 65),
        );
        final worker = _Worker()
          ..language = 'ja'
          ..uniqueText = true;
        final first = Completer<String>();
        final calls = <String>[];
        final s = session(
          () => worker,
          interactive: false,
          wholeMedia: true,
          cache: await createCache(),
          translationPool: SubtitleTranslationPool(slots: 4),
          translate: (_, text, target) async {
            calls.add(text);
            if (calls.length == 1) return first.future;
            return 'translated $text';
          },
        );
        await until(() => calls.length == 2);
        expect(s.progress.completed, isEmpty);
        expect(s.cues, isEmpty);
        expect(s.recentTimings, isEmpty);
        first.complete('first');
        await until(() => s.progress.reachedEnd);
        expect(calls, ['line 0', 'line 28400', 'line 57600']);
        expect(s.cues.map((cue) => cue.text), [
          'first',
          'translated line 28400',
          'translated line 57600',
        ]);
        expect(s.cues.map((cue) => cue.startMs), [0, 29200, 58400]);
        expect(s.recentTimings, hasLength(3));
      },
    );

    test(
      'failure ahead does not skip a chunk or discard earlier work',
      () async {
        await preferences.setSource('ja');
        await preferences.setTarget('vi');
        native.state = native.state.copyWith(
          duration: const Duration(seconds: 58),
        );
        final worker = _Worker()
          ..language = 'ja'
          ..uniqueText = true;
        final first = Completer<String>();
        var calls = 0;
        final s = session(
          () => worker,
          interactive: false,
          wholeMedia: true,
          translationPool: SubtitleTranslationPool(slots: 2),
          translate: (_, text, target) async {
            if (++calls == 1) return first.future;
            throw StateError('second translation failed');
          },
        );
        await until(() => calls == 2);
        expect(s.progress.completed, isEmpty);
        first.complete('first');
        await until(() => s.phase == SubtitlePhase.failed);
        expect(s.error, contains('second translation failed'));
        expect(s.progress.processedUntil?.inMilliseconds, 29200);
        expect(s.cues.single.text, 'first');
        expect(calls, 2);
      },
    );

    test('another video using the same model disables lookahead', () async {
      final pool = SubtitleTranslationPool(
        slots: 4,
        createRuntime: (_) => _Translator(),
      );
      final model = models.getManagedModels().firstWhere(
        (m) => m.purpose == LocalModelPurpose.translation,
      );
      final first = pool.acquire(model);
      expect(pool.canLookAhead(model), isTrue);
      final other = pool.acquire(model);
      expect(pool.canLookAhead(model), isFalse);
      await other.dispose();
      expect(pool.canLookAhead(model), isTrue);
      await first.dispose();
      expect(SubtitleTranslationPool(slots: 1).canLookAhead(model), isFalse);
    });

    test('ASR fills a bounded queue while translation is blocked', () async {
      await preferences.setSource('ja');
      await preferences.setTarget('vi');
      native.state = native.state.copyWith(
        duration: const Duration(minutes: 3),
      );
      final worker = _Worker()
        ..language = 'ja'
        ..uniqueText = true;
      final held = Completer<String>();
      var translations = 0;
      final s = session(
        () => worker,
        interactive: false,
        wholeMedia: true,
        cache: await createCache(),
        translate: (_, text, target) =>
            ++translations == 1 ? held.future : Future.value('dịch $text'),
      );
      await until(() => translations == 1 && worker.requests.length == 4);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(
        worker.requests.length,
        1 + LocalSubtitleSession.batchPrefetchChunks,
      );
      expect(s.progress.completed, isEmpty);
      expect(s.recentTimings, isEmpty);
      held.complete('dịch đầu tiên');
      await until(() => s.progress.reachedEnd);
      expect(worker.requests.map((r) => r['start_ms']), [
        0,
        28400,
        57600,
        86800,
        116000,
        145200,
        174400,
      ]);
      expect(s.recentTimings.length, 7);
      expect(
        s.recentTimings.every(
          (sample) => sample.translationMs != null && sample.cacheMs != null,
        ),
        isTrue,
      );
      expect(
        s.recentTimings.fold<int>(0, (sum, sample) => sum + sample.mediaMs),
        180000,
      );
    });

    test(
      'batch restart discards queued recognition from the old generation',
      () async {
        await preferences.setSource('ja');
        await preferences.setTarget('vi');
        native.state = native.state.copyWith(
          duration: const Duration(seconds: 120),
        );
        final worker = _Worker()
          ..language = 'ja'
          ..uniqueText = true;
        final held = Completer<String>();
        var translated = 0;
        final s = session(
          () => worker,
          interactive: false,
          wholeMedia: true,
          translate: (_, text, target) =>
              ++translated == 1 ? held.future : Future.value('fresh'),
        );
        await until(() => translated == 1 && worker.requests.length == 4);
        s.restart();
        held.complete('stale');
        await until(() => s.progress.reachedEnd);
        expect(worker.requests.map((r) => r['start_ms']), [
          0,
          28400,
          57600,
          86800,
          0,
          28400,
          57600,
          86800,
          116000,
        ]);
        expect(s.cues.every((c) => c.text == 'fresh'), isTrue);
      },
    );

    test('a chunk translates its cues concurrently, in order', () async {
      await preferences.setSource('ja');
      await preferences.setTarget('vi');
      native.state = native.state.copyWith(
        duration: const Duration(seconds: 29),
      );
      final worker = _Worker()
        ..language = 'ja'
        ..gate = Completer<Map<String, dynamic>>();
      final gates = <Completer<String>>[];
      var active = 0, peak = 0;
      final s = session(
        () => worker,
        interactive: false,
        wholeMedia: true,
        translationPool: SubtitleTranslationPool(
          slots: 3,
          createRuntime: (_) => _Translator(),
        ),
        translate: (_, text, target) async {
          active++;
          if (active > peak) peak = active;
          final gate = Completer<String>();
          gates.add(gate);
          try {
            return await gate.future;
          } finally {
            active--;
          }
        },
      );
      await until(() => worker.requests.isNotEmpty);
      worker.gate!.complete({
        'language': 'ja',
        'segments': [
          for (var i = 0; i < 5; i++)
            {'start_ms': i * 5000, 'end_ms': i * 5000 + 4000, 'text': 'câu $i'},
        ],
      });
      await until(() => gates.length == 3);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(gates.length, 3); // Bounded by the pool's slots.
      for (var i = 0; i < 5; i++) {
        await until(() => gates.length > i);
        gates[i].complete('dịch $i');
      }
      await until(() => s.cues.length == 5);
      expect(peak, 3);
      expect(s.cues.map((c) => c.original), [
        for (var i = 0; i < 5; i++) 'câu $i',
      ]);
      expect(s.cues.map((c) => c.text), [
        for (var i = 0; i < 5; i++) 'dịch $i',
      ]);
    });
  });

  test('long segments split at sentences, timed by characters', () {
    final parts = splitSubtitleSegment(
      'This is the first sentence here. And here is a second one, '
      'which is longer than the first.',
      10000,
      22000,
    );
    expect(parts.length, 2);
    expect(parts[0].text, 'This is the first sentence here.');
    expect(parts[0].startMs, 10000);
    expect(parts[1].startMs, parts[0].endMs);
    expect(parts[1].endMs, 22000);
    expect(parts[1].text, startsWith('And here'));
    // Short or unbreakable text stays one cue.
    expect(splitSubtitleSegment('Hello there. Bye.', 0, 9000).length, 1);
    expect(
      splitSubtitleSegment('word ' * 20, 0, 12000).single.text,
      'word ' * 20,
    );
    // A decimal point is not a sentence end.
    expect(
      splitSubtitleSegment(
        'Version 3.5 is out now and it is much faster than before for all',
        0,
        12000,
      ).length,
      1,
    );
    final japanese = splitSubtitleSegment(
      '今日はとても良い天気ですね。明日も晴れるといいのですが、どうでしょうか。',
      0,
      10000,
      minChars: 10,
    );
    expect(japanese.map((p) => p.text), [
      '今日はとても良い天気ですね。',
      '明日も晴れるといいのですが、どうでしょうか。',
    ]);
  });

  test('overlap matching respects words and unspaced text', () {
    expect(
      trimSubtitleOverlap('Xin chào thế giới', 'thế giới hôm nay'),
      'hôm nay',
    );
    expect(trimSubtitleOverlap('你好世界', '世界和平'), '和平');
    expect(trimSubtitleOverlap('time', 'timeless story'), 'timeless story');
  });
}
