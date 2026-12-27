import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../models/local_ai/local_ai_advisor_model.dart';
import '../local_ai/gguf_llama_cpp_runtime.dart';
import '../local_ai/local_ai_advisor_service.dart';
import '../local_ai/model_placement.dart';
import '../local_ai/subtitle_model_catalog.dart';
import 'media_kit_playback.dart';
import 'mobile_subtitle_worker.dart';
import 'mobile_translation_packs.dart';
import 'subtitle_activity.dart';
import 'subtitle_batch/subtitle_generated_metadata.dart';
import 'subtitle_preferences.dart';
import 'subtitle_worker.dart';
import 'subtitle_progress.dart';
import 'subtitle_cache.dart';
import 'subtitle_srt.dart';
import 'subtitle_stage_timings.dart';
import 'subtitle_translation_pool.dart';

export 'subtitle_progress.dart';
export 'subtitle_cache.dart' show LocalSubtitleCue;

part 'playback_subtitle_models.dart';

typedef SubtitleModelStatus = ({String name, ModelPlacement placement});
typedef SubtitleModelStatuses = ({
  SubtitleModelStatus speech,
  SubtitleModelStatus translation,
});

/// Bounded look-ahead for seekable desktop media. Native code owns all PCM and
/// model work; this class schedules small cue messages against the media clock.
class LocalSubtitleSession extends ChangeNotifier {
  final PlaybackPlayer player;
  final SubtitlePreferences preferences;
  final LocalAiAdvisorService models;
  final SubtitleCache? cache;
  final Future<String?> Function()? sourceFingerprint;

  /// Full players generate to the end of the media, paused or not. A compact
  /// preview (the file browser pane) stays within [previewRunwayMs] of the
  /// playhead so selecting a video does not process the whole file.
  final bool continuous;
  static const previewRunwayMs = 30000;

  /// Finished subtitles this far ahead of the playhead need no model yet. What
  /// is left covers loading the weights and recognizing the next chunk.
  static const savedRunwayMs = 60000;

  /// Whisper always encodes a 30 s window, so an eight-second chunk pays for
  /// the whole window. Long chunks plus the overlap fill it exactly; the
  /// worker clamps a request to 30 s, so they must never exceed it.
  static const shortChunkMs = 8000, longChunkMs = 29200, chunkOverlapMs = 800;

  /// Unprocessed runway ahead of the playhead before a watched video switches
  /// to long chunks. The first subtitles after opening or seeking still come
  /// from short chunks.
  static const longChunkRunwayMs = 20000;

  /// Media time a confident Auto language stays valid in a batch job; the
  /// worker then checks again.
  static const batchLanguageReuseMs = 600000;

  /// A player the user is watching. The batch queue creates its sessions with
  /// false; full interactive players report [SubtitleActivity] so the queue
  /// yields to them.
  final bool interactive;

  /// Covers the whole media even without writing a file: gaps behind the
  /// cursor are filled once the rest is done. Batch jobs need it to finish.
  final bool wholeMedia;
  bool _reportedActive = false;

  /// Writes SRT sidecars in the automatic file modes.
  final SubtitleSrtWriter srtWriter;
  String? _exportToken;
  bool _committedThisGeneration = false;
  bool _exportPrompt = false;
  bool _nonLocalReported = false;
  SubtitleExportNotice? _exportNotice;
  String? _cacheKey;
  String? _configuredCacheKey;

  /// Identity of the generated cache, including the models and audio track.
  String? get generatedCacheKey => _cacheKey;
  bool _cacheChecked = false;
  bool _forceConfiguredCache = false;
  int? _cacheRevision;
  int _cacheChunkCount = 0;
  int _cacheReadPosition = -100000;
  int? _cacheTrack;
  SubtitleCacheState _cacheState = SubtitleCacheState.unavailable;
  bool get canRegenerate => cache != null && _cacheKey != null;
  final SubtitleWorker Function() createWorker;
  final GgufLlamaCppLocalAiChatRuntime Function() createTranslator;
  final SubtitleTranslationPool? translationPool;
  final PlaybackSubtitleModels? playbackModels;
  Future<(Object, StackTrace)?>? _translationPreparation;
  final Future<String> Function(InstalledLocalModel, String, String)?
  translateText;
  final List<LocalSubtitleCue> _cues = [];
  LocalSubtitleCue? _partialCue;
  final List<SubtitleTimeRange> _completed = [];
  SubtitleTimeRange? _pending;
  SubtitleWorkStage _stage = SubtitleWorkStage.idle;
  String? _modelName;
  String? _detectedLanguage;
  int _lastProgressSecond = -1;
  bool _lastLagging = false;
  int _lastDurationMs = 0;
  final _subscriptions = <StreamSubscription<dynamic>>[];
  final _releases = <LocalModelPurpose, void Function()>{};
  SubtitleWorker? _worker;
  String? _workerModelPath, _translatorModelPath;
  bool _translationBusy = false;
  Future<void>? _workerStart;
  Future<void>? _modelShutdown;
  _RecognitionTask? _recognitionTask;
  final _prefetched = <_RecognitionTask>[];

  /// Only small recognition results queue up, never PCM or model tensors.
  /// Keep interactive seek latency unchanged, but let batch ASR work ahead
  /// independently of the slower translation stage.
  static const batchPrefetchChunks = 3;
  final _recentTimings = <SubtitleChunkTiming>[];
  List<SubtitleChunkTiming> get recentTimings =>
      List.unmodifiable(_recentTimings);

  /// Smoothed native recognition time per media millisecond, since chunk
  /// lengths vary; null until one chunk was measured.
  double? _recognitionRate;

  /// Translation streams in flight; batch chunks translate cues concurrently.
  int _translationStreams = 0;
  // Translation prompts are independent of surrounding cues. Keep exact
  // matches only, scoped to this batch video and its current generation.
  final _recentTranslations = <(String, String, String), Future<String?>>{};

  /// Wall time per media time above which short chunks cannot stay ahead of
  /// playback (e.g. Large v3 Turbo on a CPU measures about 1.6).
  @visibleForTesting
  static double slowShortChunkRate = .6;

  /// Short chunks proved too slow for this generation: the runway would never
  /// reach [longChunkRunwayMs], so long chunks are used even at the playhead.
  bool _longChunksLatched = false;

  /// Measured time to load the speech worker, the cost of killing it.
  int? _workerLoadMs;

  /// Set after a cache failure that may have lost evicted cues; the session
  /// then regenerates in memory instead of trusting stale processed ranges.
  bool _cacheDisabled = false;

  /// Advanced by seeks. A chunk started for an older cursor is abandoned
  /// without unloading models; [_generation] still guards setting changes.
  int _epoch = 0;
  late String _settingsSnapshot = _settingsSignature;
  late SubtitleVad _sessionVad = preferences.vad.forModel(
    preferences.speechModel,
  );
  late String _modelsSnapshot = _modelsSignature;
  late String _audioSelection = player.state.track.audio.id;
  final _clock = Stopwatch()..start();
  int _lastTickMs = 0;
  SubtitleTranslator? _translator;
  Timer? _timer;
  Timer? _refreshTimer;
  Timer? _seekDebounce;
  bool _refreshing = false;
  int _generation = 0, _nextMs = 0, _lastPosition = 0;
  int? _busyGeneration;
  int? _closedGeneration;
  bool get _disposed => _closedGeneration != null;

  /// Used by the performance overlay and queue. A file with cached subtitles can
  /// still have warm models waiting in the current player window.
  SubtitleModelStatuses? get modelStatuses {
    if (_disposed || !preferences.enabled) return null;
    final parked = playbackModels?._waiting;
    final matching =
        parked?.settings == _settingsSnapshot &&
            parked?.signature == _modelsSnapshot
        ? parked
        : null;
    final worker = _worker ?? matching?.worker;
    final translator = _translator ?? matching?.translator;
    const unloaded = ModelPlacement(ModelDevice.unloaded);
    const loading = ModelPlacement(ModelDevice.loading);
    String name(String id) => models.catalogEntryFor(id)?.displayName ?? id;
    return (
      speech: (
        name: name(preferences.speechModel),
        placement: _workerStart != null
            ? loading
            : worker?.placement ?? unloaded,
      ),
      translation: (
        name: name(preferences.translationModel),
        placement: _translationBusy
            ? loading
            : translator?.placement ?? unloaded,
      ),
    );
  }

  SubtitlePhase phase = SubtitlePhase.off;
  String? error;
  String _text = '', _original = '';
  String get text => _text;
  String get original => _original;

  /// Session-only adjustment. Negative values show captions earlier.
  final displayDelayMs = ValueNotifier<int>(0);
  int? _captionFromMs, _captionUntilMs;

  bool get lagging =>
      preferences.enabled &&
      (phase == SubtitlePhase.processing || phase == SubtitlePhase.loading) &&
      player.state.position.inMilliseconds > _nextMs + 2000 &&
      _unprocessedAt(player.state.position.inMilliseconds) ==
          player.state.position.inMilliseconds;
  List<LocalSubtitleCue> get cues => List.unmodifiable(_cues);
  SubtitleProgress get progress => SubtitleProgress(
    phase: phase,
    stage: _stage,
    modelName: _modelName,
    duration: player.state.duration,
    position: player.state.position,
    completed: List.unmodifiable(_completed),
    pending: _pending,
    lagging: lagging,
    error: error,
    cacheState: _cacheState,
    sourceLanguage: preferences.resolvedSourceLanguage == 'auto'
        ? (_detectedLanguage ?? 'auto')
        : preferences.resolvedSourceLanguage,
    targetLanguage: preferences.resolvedTarget,
  );

  void _work(SubtitleWorkStage stage, String name) {
    _stage = stage;
    _modelName = name;
    notifyListeners();
  }

  void _markProcessed(int start, int end) {
    if (end <= start) return;
    final from = Duration(milliseconds: start);
    final to = Duration(milliseconds: end);
    final sorted = [..._completed, SubtitleTimeRange(from, to)]
      ..sort((a, b) => a.start.compareTo(b.start));
    _completed.clear();
    for (final range in sorted) {
      if (_completed.isNotEmpty && _completed.last.end >= range.start) {
        final old = _completed.removeLast();
        _completed.add(
          SubtitleTimeRange(
            old.start,
            old.end > range.end ? old.end : range.end,
          ),
        );
      } else {
        _completed.add(range);
      }
    }
  }

  LocalSubtitleSession({
    required this.player,
    required this.preferences,
    required this.models,
    SubtitleWorker Function()? createWorker,
    GgufLlamaCppLocalAiChatRuntime Function()? createTranslator,
    this.translationPool,
    this.playbackModels,
    this.translateText,
    this.cache,
    this.sourceFingerprint,
    this.continuous = true,
    this.interactive = true,
    this.wholeMedia = false,
    SubtitleSrtWriter? srtWriter,
  }) : srtWriter = srtWriter ?? SubtitleSrtWriter(preferences.prefs),
       createWorker =
           createWorker ??
           (() => MobileSubtitleWorker.supported
               ? MobileSubtitleWorker()
               : SubtitleWorker(
                   onProcessStarted: playbackModels?._trackProcess,
                   // A watched video must keep up even when other apps are busy.
                   background: !interactive || !continuous,
                 )),
       createTranslator =
           createTranslator ??
           (() => GgufLlamaCppLocalAiChatRuntime(
             reportPlacement: interactive,
             onProcessStarted: playbackModels?._trackProcess,
             backgroundInference: !interactive || !continuous,
             maxResponseTokens: 512,
             allowCpuFallback: true,
             parallelSlots: 1,
             threads: (Platform.numberOfProcessors ~/ 2).clamp(1, 6),
           )) {
    _audioSelection = player.state.track.audio.id;
    preferences.addListener(_preferencesChanged);
    if (preferences.mobile) {
      _subscriptions.add(
        MobileTranslationPacks.instance.changes.listen((code) {
          if (preferences.translationModel == MobileTranslationPacks.id &&
              MobileTranslationPacks.requiredFor(
                _detectedLanguage ?? preferences.resolvedSourceLanguage,
                preferences.resolvedTarget,
              ).contains(code)) {
            restart();
          }
        }),
      );
    }
    _subscriptions.add(
      models.onInstalledModelsChanged.listen((_) {
        if (_modelsSnapshot != _modelsSignature) restart();
      }),
    );
    _subscriptions.add(
      player.stream.track.listen((track) {
        if (track.audio.id != _audioSelection) {
          _audioSelection = track.audio.id;
          _restart(debounce: true);
        }
      }),
    );
    if (interactive) {
      _subscriptions.add(player.stream.position.listen(_onPosition));
      displayDelayMs.addListener(_onDisplayDelayChanged);
    }
    _timer = Timer.periodic(const Duration(milliseconds: 100), (_) => _tick());
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => _refresh(),
    );
    restart();
  }

  @override
  void notifyListeners() {
    _reportActivity();
    super.notifyListeners();
  }

  void _reportActivity() {
    // A file-browser preview only fills a short runway; making the queue
    // reload its models for every clicked video would cost more.
    final active =
        interactive &&
        continuous &&
        !_disposed &&
        preferences.enabled &&
        // Reading saved subtitles needs no GPU the queue would have to yield.
        _stage != SubtitleWorkStage.readingCache &&
        (phase == SubtitlePhase.loading || phase == SubtitlePhase.processing);
    if (active) SubtitleActivity.beat();
    if (active == _reportedActive) return;
    _reportedActive = active;
    SubtitleActivity.local.value += active ? 1 : -1;
  }

  Future<void> _refresh() async {
    if (_disposed || _refreshing) return;
    _refreshing = true;
    if (_reportedActive) SubtitleActivity.beat();
    try {
      await models.refreshInstalledModels();
      if (!_disposed) await preferences.refresh();
      if (!_disposed &&
          cache != null &&
          _cacheRevision != null &&
          await cache!.revision() != _cacheRevision) {
        restart();
      }
    } catch (_) {
      // A transient preference-store read must not interrupt ongoing playback.
    } finally {
      _refreshing = false;
    }
  }

  InstalledLocalModel? _model(String id, LocalModelPurpose purpose) {
    for (final model in models.getManagedModels()) {
      if (model.catalogId == id && model.purpose == purpose) return model;
    }
    return null;
  }

  String get _settingsSignature =>
      '${preferences.enabled}|${preferences.speechModel}|'
      '${preferences.vad.forModel(preferences.speechModel).name}|'
      '${preferences.translationModel}|${preferences.resolvedSourceLanguage}|${preferences.resolvedTarget}';
  String get _modelsSignature => [
    _model(preferences.speechModel, LocalModelPurpose.speech)?.toJson(),
    _model(
      preferences.translationModel,
      LocalModelPurpose.translation,
    )?.toJson(),
  ].toString();

  void _preferencesChanged() {
    if (_settingsSnapshot != _settingsSignature) {
      restart();
    } else {
      // Display-only changes must not unload models or invalidate finished text.
      // A new file mode may need a sidecar for subtitles that are already done.
      unawaited(_checkExport(settingsChanged: true));
      notifyListeners();
    }
  }

  /// "Ask" mode: true once after the whole video was generated in this
  /// session. The UI consumes it and offers a save action; it never opens a
  /// dialog by itself.
  bool takeExportPrompt() {
    final prompt = _exportPrompt;
    _exportPrompt = false;
    return prompt;
  }

  /// The latest automatic sidecar result, consumed by the UI once.
  SubtitleExportNotice? takeExportNotice() {
    final notice = _exportNotice;
    _exportNotice = null;
    return notice;
  }

  /// Language code used in exported file names (`video.<code>.srt`).
  String get exportLanguage => preferences.resolvedTarget;

  /// Every finished cue of the current settings, for an SRT file. Cached
  /// sessions read SQLite because only a window is kept in memory.
  Future<List<LocalSubtitleCue>> exportCues() async {
    final key = _cacheKey;
    if (cache != null && key != null) {
      final snapshot = await cache!.read(
        key,
        0,
        player.state.duration.inMilliseconds + 1,
      );
      return snapshot.cues;
    }
    return [..._cues]..sort((a, b) => a.startMs.compareTo(b.startMs));
  }

  /// Whole-media modes process regions before the playhead once everything
  /// after it is done, so the file covers the entire video.
  bool get _fillsWholeMedia =>
      continuous &&
      (wholeMedia || preferences.fileMode != SubtitleFileMode.appOnly);

  int _nextWorkStart() {
    final ahead = _unprocessedAt(_cursor);
    if (_schedulable(ahead) || !_fillsWholeMedia) return ahead;
    final first = _unprocessedAt(0);
    return _schedulable(first) ? first : ahead;
  }

  Future<void> _checkExport({
    bool finishing = false,
    bool settingsChanged = false,
  }) async {
    // Previews never write files: selecting a short clip must not litter.
    if (_disposed || !continuous || !preferences.enabled) return;
    // Loading a finished timeline (including a batch result) is playback,
    // not a request to write another sidecar with the player's settings.
    if (!_committedThisGeneration && !settingsChanged) return;
    final mode = preferences.fileMode;
    if (mode == SubtitleFileMode.appOnly ||
        (!finishing && !progress.reachedEnd)) {
      return;
    }
    // A document provider grants access to a single URI, not its siblings.
    // Let the user pick an SRT destination even in automatic folder mode.
    final prompt =
        mode == SubtitleFileMode.askWhenDone ||
        (preferences.mobile &&
            player.subtitleCacheSource?.startsWith('content://') == true);
    final token = prompt
        ? '$_generation|${mode.name}'
        : '$_generation|${mode.name}|${preferences.bilingual}|${player.state.duration.inMilliseconds}';
    if (_exportToken == token) return;
    _exportToken = token;
    if (prompt) {
      // Reopening a video that was finished earlier does not prompt again.
      if (_committedThisGeneration) {
        _exportPrompt = true;
        notifyListeners();
      }
      return;
    }
    final generation = _generation;
    await _writeSidecar(mode, generation, player.subtitleCacheSource);
    // The final chunk publishes its completion and notice together.
    if (!finishing && !_disposed && generation == _generation) {
      notifyListeners();
    }
  }

  Future<void> _writeSidecar(
    SubtitleFileMode mode,
    int generation,
    String? source, {
    List<LocalSubtitleCue>? savedCues,
  }) async {
    final video = subtitleLocalVideoPath(source);
    if (video == null) {
      if (!_nonLocalReported) {
        _nonLocalReported = true;
        _exportNotice = const SubtitleExportNotice(localOnly: true);
      }
      return;
    }
    final language = exportLanguage;
    final bilingual = preferences.bilingual;
    try {
      final cues = savedCues ?? await exportCues();
      // Closing the player must not cancel a completed video's pending save.
      // A restart or change of output settings still invalidates the request.
      if (generation != (_closedGeneration ?? _generation) ||
          mode != preferences.fileMode ||
          bilingual != preferences.bilingual ||
          cues.isEmpty) {
        return;
      }
      final result = await srtWriter.write(
        videoPath: video,
        language: language,
        mode: mode,
        bytes: srtBytes(formatSrt(cues, bilingual: bilingual)),
      );
      if (_disposed || generation != _generation || !result.changed) return;
      _exportNotice = SubtitleExportNotice(path: result.path);
    } catch (e) {
      if (_disposed || generation != _generation) return;
      _exportNotice = SubtitleExportNotice(error: e);
    }
  }

  /// Generation continues from the playhead to the end of the media, also
  /// while paused; only disposing the session (leaving or closing the player)
  /// or disabling subtitles stops it. Models are not loaded for it while saved
  /// subtitles still cover [savedRunwayMs].
  bool get _needsWork =>
      !_disposed &&
      preferences.enabled &&
      _seekDebounce == null &&
      phase != SubtitlePhase.failed &&
      phase != SubtitlePhase.missingModels &&
      ((_schedulable(_nextWorkStart()) && !_savedSubtitlesSuffice) ||
          (_cacheKey != null &&
              player.state.position.inMilliseconds - _cacheReadPosition >=
                  10000));

  /// Only a watched cold start waits: loaded models keep generating ahead, and jobs
  /// that must cover the whole media (batch, SRT file modes) need them now.
  bool get _savedSubtitlesSuffice {
    if (!interactive || _worker != null || _fillsWholeMedia) return false;
    final position = player.state.position.inMilliseconds;
    return _unprocessedAt(position) - position >
        savedRunwayMs * math.max(1, player.state.rate);
  }

  bool _schedulable(int position) =>
      position < player.state.duration.inMilliseconds &&
      (continuous ||
          position <= player.state.position.inMilliseconds + previewRunwayMs);

  /// The next position to recognize. Falling more than eight seconds behind
  /// playback skips ahead to the playhead instead of restarting the session.
  int get _cursor {
    final position = player.state.position.inMilliseconds;
    return _nextMs < position - 8000 ? position : _nextMs;
  }

  void _drive() {
    if (_needsWork && _busyGeneration == null) unawaited(_process(_generation));
  }

  void _dropWorker() {
    final old = _worker;
    _worker = null;
    _workerModelPath = null;
    _workerStart = null;
    _releases.remove(LocalModelPurpose.speech)?.call();
    if (old != null) _trackModelShutdown(old.stop());
  }

  void _dropTranslator() {
    final old = _translator;
    final preparation = _translationPreparation;
    _translator = null;
    _translatorModelPath = null;
    _translationBusy = false;
    _translationStreams = 0;
    _translationPreparation = null;
    _releases.remove(LocalModelPurpose.translation)?.call();
    if (old != null) {
      _trackModelShutdown(
        Future.wait<void>([
          old.dispose(),
          if (preparation != null) preparation.then<void>((_) {}),
        ]).then<void>((_) {}),
      );
    }
  }

  // Cancelling a request wakes the old generation before its native process
  // has exited. Keep a separate barrier for the actual model shutdown.
  void _trackModelShutdown(Future<void> shutdown) {
    final previous = _modelShutdown;
    final closing = Future.wait<void>([?previous, shutdown]).then<void>((_) {});
    _modelShutdown = closing;
    unawaited(
      closing.then<void>(
        (_) {
          if (identical(_modelShutdown, closing)) _modelShutdown = null;
        },
        onError: (Object _, StackTrace _) {
          // The next generation observes the failure rather than loading another
          // model while the old model may still own GPU memory.
        },
      ),
    );
  }

  void restart() => _restart();

  void _restart({bool debounce = false}) {
    if (_disposed) return;
    if (!preferences.enabled) unawaited(playbackModels?._clear());
    final vad = preferences.vad.forModel(preferences.speechModel);
    final detectorChanged = vad != _sessionVad;
    _sessionVad = vad;
    _settingsSnapshot = _settingsSignature;
    _modelsSnapshot = _modelsSignature;
    _seekDebounce?.cancel();
    _seekDebounce = null;
    final speechPath = _model(
      preferences.speechModel,
      LocalModelPurpose.speech,
    )?.localPath;
    final translationPath = _model(
      preferences.translationModel,
      LocalModelPurpose.translation,
    )?.localPath;
    if (!preferences.enabled ||
        detectorChanged ||
        _workerModelPath != speechPath ||
        _workerStart != null ||
        _recognitionTask?.done == false) {
      _dropWorker();
    }
    if (!preferences.enabled ||
        _translatorModelPath != translationPath ||
        _translationBusy ||
        _translationStreams > 0) {
      _dropTranslator();
    }
    _recognitionTask = null;
    _prefetched.clear();
    _recentTranslations.clear();
    _recentTimings.clear();
    _longChunksLatched = false;
    _generation++;
    _nextMs = player.state.position.inMilliseconds;
    _lastPosition = _nextMs;
    _lastTickMs = _clock.elapsedMilliseconds;
    _cues.clear();
    _partialCue = null;
    _completed.clear();
    _cacheKey = null;
    _configuredCacheKey = null;
    _cacheChecked = false;
    _committedThisGeneration = false;
    _cacheRevision = null;
    _cacheReadPosition = -100000;
    _cacheTrack = null;
    _cacheState = cache == null
        ? SubtitleCacheState.unavailable
        : _cacheDisabled
        ? SubtitleCacheState.failed
        : SubtitleCacheState.checking;
    _pending = null;
    // Saved subtitles may make loading unnecessary, so don't announce it
    // before the cache was read.
    _stage = !preferences.enabled
        ? SubtitleWorkStage.idle
        : _modelShutdown != null
        ? SubtitleWorkStage.unloadingModels
        : _cacheState == SubtitleCacheState.checking
        ? SubtitleWorkStage.readingCache
        : SubtitleWorkStage.loadingSpeech;
    _modelName = _stage == SubtitleWorkStage.readingCache
        ? ''
        : models.catalogEntryFor(preferences.speechModel)?.displayName;
    _detectedLanguage = null;
    _lastProgressSecond = -1;
    _text = '';
    _original = '';
    error = null;
    phase = preferences.enabled ? SubtitlePhase.loading : SubtitlePhase.off;
    notifyListeners();
    if (preferences.enabled) {
      if (debounce) {
        _seekDebounce = Timer(const Duration(milliseconds: 200), () {
          _seekDebounce = null;
          _drive();
        });
      } else {
        unawaited(_process(_generation));
      }
    }
  }

  // Update the overlay on the player's clock. Keep work scheduling and seek
  // detection on the slower timer, independent of any display correction.
  void _onPosition(Duration position) {
    if (_disposed || !preferences.enabled) return;
    final at = position.inMilliseconds - displayDelayMs.value;
    // Between boundaries the same cues remain visible. A backward seek
    // before the last lookup always recomputes the active set.
    if (_captionFromMs != null &&
        at >= _captionFromMs! &&
        (_captionUntilMs == null || at < _captionUntilMs!)) {
      return;
    }
    if (_updateCaption(at)) notifyListeners();
  }

  int get _displayPosition =>
      player.state.position.inMilliseconds - displayDelayMs.value;

  void _onDisplayDelayChanged() {
    if (!_disposed && preferences.enabled && _updateCaption(_displayPosition)) {
      notifyListeners();
    }
  }

  void _tick() {
    if (_disposed || !preferences.enabled) return;
    final position = player.state.position.inMilliseconds;
    // Also pick up streaming translations and players without position events.
    final changed = _updateCaption(_displayPosition);
    // Continuous playback changes at most ~400 ms/tick at 2x; a larger jump is
    // a seek. It moves the cursor but keeps finished cues and warm models.
    final elapsed = _clock.elapsedMilliseconds - _lastTickMs;
    _lastTickMs = _clock.elapsedMilliseconds;
    final expectedAdvance = math.max(
      1800,
      elapsed * player.state.rate * 1.5 + 500,
    );
    if (position < _lastPosition - 500 ||
        position > _lastPosition + expectedAdvance) {
      _seek(position);
      return;
    }
    _lastPosition = position;
    final currentLagging = lagging;
    final currentDuration = player.state.duration.inMilliseconds;
    // The player can refine its duration without scheduling another chunk.
    if (currentDuration != _lastDurationMs && _busyGeneration == null) {
      unawaited(_checkExport());
    }
    if (changed ||
        position ~/ 1000 != _lastProgressSecond ||
        currentLagging != _lastLagging ||
        currentDuration != _lastDurationMs) {
      _lastProgressSecond = position ~/ 1000;
      _lastLagging = currentLagging;
      _lastDurationMs = currentDuration;
      notifyListeners();
    }
    _drive();
  }

  bool _updateCaption(int position) {
    _captionFromMs = position;
    _captionUntilMs = null;
    // Cues published during translation can be out of order until commit.
    String? visibleText;
    String? visibleOriginal;
    void include(LocalSubtitleCue cue) {
      if (position >= cue.endMs) return;
      final boundary = cue.startMs > position ? cue.startMs : cue.endMs;
      if (_captionUntilMs == null || boundary < _captionUntilMs!) {
        _captionUntilMs = boundary;
      }
      if (cue.startMs > position) return;
      visibleText = visibleText == null
          ? cue.text
          : '$visibleText\n${cue.text}';
      visibleOriginal = visibleOriginal == null
          ? cue.original
          : '$visibleOriginal\n${cue.original}';
    }

    for (final cue in _cues) {
      include(cue);
    }
    if (_partialCue case final cue?) include(cue);
    final text = visibleText ?? '';
    final original = visibleOriginal ?? '';
    if (text == _text && original == _original) return false;
    _text = text;
    _original = original;
    return true;
  }

  /// A position-only change. Finished cues, processed ranges, the cache key
  /// and loaded models stay valid; only work for the old cursor is abandoned.
  void _seek(int position) {
    if (_disposed) return;
    if (phase == SubtitlePhase.failed || phase == SubtitlePhase.missingModels) {
      // Nothing warm survives a failure; a seek retries as it always did.
      _restart(debounce: true);
      return;
    }
    _lastPosition = position;
    final pending = _pending;
    final next = _unprocessedAt(position);
    if (pending != null &&
        next >= pending.start.inMilliseconds &&
        next < pending.end.inMilliseconds) {
      // Seeking within finished media (arrow keys, small drags) still needs
      // the chunk being generated next; keep it and only show cached cues.
      unawaited(_readCacheWindow(_generation, position));
      notifyListeners();
      return;
    }
    _epoch++;
    _nextMs = position;
    _partialCue = null;
    _pending = null;
    _prefetched.clear();
    // During scrubbing, allow an in-flight request to finish while the
    // cursor settles. Even the first chunk can finish faster than a reload.
    final task = _recognitionTask;
    final rate = _recognitionRate, load = _workerLoadMs;
    final expected = rate == null || task == null
        ? null
        : rate * (task.end - task.start);
    final pendingTask = task != null && !task.done ? task : null;
    if (playbackModels == null &&
        pendingTask != null &&
        (expected == null ||
            load == null ||
            expected - pendingTask.runningMs > load)) {
      _dropWorker();
    }
    if (_stage != SubtitleWorkStage.loadingSpeech &&
        _stage != SubtitleWorkStage.loadingTranslation) {
      _stage = SubtitleWorkStage.idle;
    }
    if (phase == SubtitlePhase.processing) phase = SubtitlePhase.ready;
    unawaited(_readCacheWindow(_generation, position));
    _seekDebounce?.cancel();
    final epoch = _epoch, generation = _generation;
    _seekDebounce = Timer(const Duration(milliseconds: 200), () async {
      if (playbackModels != null && pendingTask != null) {
        final remaining = (load ?? 0).clamp(800, 3000);
        final result = await pendingTask.future
            .then<bool>((outcome) => outcome.error == null)
            .timeout(Duration(milliseconds: remaining), onTimeout: () => false);
        if (_disposed || epoch != _epoch || generation != _generation) return;
        if (!result && _recognitionTask == pendingTask) _dropWorker();
      }
      _seekDebounce = null;
      _drive();
    });
    notifyListeners();
  }

  /// Shows cached cues at a new position without waiting for a busy chunk.
  Future<void> _readCacheWindow(int generation, int position) async {
    final key = _cacheKey;
    final revision = _cacheRevision;
    if (cache == null || key == null || revision == null) return;
    if (position >= _cacheReadPosition &&
        position - _cacheReadPosition < 10000) {
      return;
    }
    _cacheReadPosition = -100000;
    try {
      final cues = await cache!.readWindow(
        key,
        revision,
        math.max(0, position - 60000),
        position + 30000,
      );
      if (_disposed || generation != _generation || key != _cacheKey) return;
      // A later seek can complete first. Only reuse this window when it
      // still covers the current playhead, including silent intervals.
      final offset = player.state.position.inMilliseconds - position;
      if (offset < 0 || offset >= 10000) return;
      _cacheReadPosition = position;
      if (cues.isEmpty) return;
      _mergeCues(cues);
      notifyListeners();
    } catch (_) {
      // The next chunk reads the cache again and records any failure.
    }
  }

  void _mergeCues(Iterable<LocalSubtitleCue> cues) {
    final byTime = {
      for (final c in [..._cues, ...cues]) '${c.startMs}:${c.endMs}': c,
    };
    _cues
      ..clear()
      ..addAll(byTime.values)
      ..sort((a, b) => a.startMs.compareTo(b.startMs));
    _trimCues();
    if (interactive) _updateCaption(_displayPosition);
  }

  /// Cached cues can be read again, so only a window around the playhead is
  /// kept. Without a cache every generated cue stays in memory (a few MB for a
  /// feature film); dropping them would leave processed ranges blank forever.
  void _trimCues() {
    if (cache == null || _cacheKey == null) return;
    final position = player.state.position.inMilliseconds;
    _cues.removeWhere(
      (c) =>
          (c.endMs < position - 60000 || c.startMs > position + 120000) &&
          // Overlap trimming of the next chunk needs the cue before it.
          (c.endMs < _nextMs - 10000 || c.startMs > _nextMs),
    );
  }

  /// Clears this video/configuration and cancels work before starting again.
  Future<void> regenerate() async {
    // A reused batch result belongs to the queue. Clear/regenerate the
    // player's configured version without deleting that completed result.
    final key = _configuredCacheKey ?? _cacheKey;
    if (cache == null || key == null) return;
    _forceConfiguredCache = true;
    _generation++;
    try {
      await cache!.clear(key: key);
      if (!_disposed) restart();
    } catch (_) {
      if (!_disposed) {
        _cacheState = SubtitleCacheState.failed;
        restart();
      }
      rethrow;
    }
  }

  String _modelVersion(String id) {
    final entry = models.catalogEntryFor(id);
    return '${entry?.sha256 ?? entry?.revision ?? 'unknown'}:${entry?.artifactFileName ?? id}';
  }

  String _keyForSettings({
    required String fingerprint,
    required int track,
    required String speech,
    required String sourceLanguage,
    required String translation,
    required String target,
  }) => subtitleCacheDigest([
    sourceLanguage == 'auto'
        ? 'subtitle-pipeline-auto-v2'
        : 'subtitle-pipeline-v1',
    // Earlier Whisper cues could span silence between distant speech bursts.
    if (preferences.mobile)
      'mobile-whisper-v1'
    else if (SubtitleModelCatalog.usesVad(speech))
      '${preferences.vad.name}-alignment-v1',
    fingerprint,
    player.state.duration.inMilliseconds,
    track,
    speech,
    _modelVersion(speech),
    sourceLanguage,
    translation,
    _modelVersion(translation),
    target,
  ]);

  bool _coversVideo(SubtitleCacheSnapshot snapshot) =>
      snapshot.ranges.length == 1 &&
      snapshot.ranges.single.start == Duration.zero &&
      snapshot.ranges.single.end.inMilliseconds >=
          player.state.duration.inMilliseconds;

  Future<void> _readCache(int generation, String source, int track) async {
    if (cache == null || _cacheDisabled) return;
    try {
      if (_cacheTrack != null && _cacheTrack != track) {
        restart();
        return;
      }
      _cacheTrack = track;
      String? fingerprintForLookup;
      if (!_cacheChecked) {
        _work(SubtitleWorkStage.readingCache, '');
        final fingerprint =
            await (sourceFingerprint?.call() ??
                subtitleSourceFingerprint(
                  player.subtitleCacheSource ?? source,
                  source,
                ));
        if (generation != _generation) return;
        _cacheChecked = true;
        if (fingerprint == null) {
          _cacheState = SubtitleCacheState.unavailable;
          return;
        }
        fingerprintForLookup = fingerprint;
        _cacheKey = _keyForSettings(
          fingerprint: fingerprint,
          track: track,
          speech: preferences.speechModel,
          sourceLanguage: preferences.resolvedSourceLanguage,
          translation: preferences.translationModel,
          target: preferences.resolvedTarget,
        );
        _configuredCacheKey = _cacheKey;
      }
      final key = _cacheKey;
      if (key == null) return;
      final position = player.state.position.inMilliseconds;
      final revision = _cacheRevision;
      // Reuse the playhead window while generating ahead. Seeks reset
      // _cacheReadPosition and still fetch cues at the new position.
      if (revision != null &&
          key == _configuredCacheKey &&
          position >= _cacheReadPosition &&
          position - _cacheReadPosition < 10000 &&
          await cache!.isCurrent(key, revision, _cacheChunkCount)) {
        return;
      }
      var snapshot = await cache!.read(
        key,
        math.max(0, position - 60000),
        position + 30000,
      );
      if (generation != _generation) return;
      // Queue rules intentionally have their own model selections. A complete
      // compatible queue result is preferable to starting a new inference job
      // merely because the player uses another model. Recompute its original
      // key to verify file identity, duration, track and artifact versions;
      // never mix partial results from different settings.
      if (interactive &&
          !_forceConfiguredCache &&
          fingerprintForLookup != null &&
          !_coversVideo(snapshot)) {
        try {
          final video = subtitleLocalVideoPath(
            player.subtitleCacheSource ?? source,
          );
          final candidates = video == null
              ? const <SubtitleGeneratedMetadata>[]
              : await cache!.batchGenerations(video);
          if (generation != _generation) return;
          for (final candidate in candidates) {
            final settings = candidate.settings;
            if (settings.vad.forModel(settings.speechModel) !=
                preferences.vad.forModel(preferences.speechModel)) {
              continue;
            }
            if (settings.targetLanguage != preferences.resolvedTarget ||
                settings.sourceLanguage != preferences.resolvedSourceLanguage) {
              continue;
            }
            final candidateKey = _keyForSettings(
              fingerprint: fingerprintForLookup,
              track: track,
              speech: settings.speechModel,
              sourceLanguage: settings.sourceLanguage,
              translation: settings.translationModel,
              target: settings.targetLanguage,
            );
            if (candidateKey == key || candidateKey != candidate.cacheKey) {
              continue;
            }
            final saved = await cache!.read(
              candidateKey,
              math.max(0, position - 60000),
              position + 30000,
            );
            if (generation != _generation) return;
            if (saved.revision != snapshot.revision || !_coversVideo(saved)) {
              continue;
            }
            _cacheKey = candidateKey;
            snapshot = saved;
            break;
          }
        } catch (_) {
          // A queue metadata failure must not disable the regular cache.
        }
      }
      if (_cacheKey != _configuredCacheKey && !_coversVideo(snapshot)) {
        // A changing timeline or lost coverage must not cause inference with
        // the current model to write into a different model's cache.
        restart();
        return;
      }
      if (_cacheRevision != null && snapshot.revision != _cacheRevision) {
        restart();
        return;
      }
      _cacheRevision = snapshot.revision;
      _cacheChunkCount = snapshot.chunkCount;
      _cacheReadPosition = position;
      _completed
        ..clear()
        ..addAll(snapshot.ranges);
      _mergeCues(snapshot.cues);
      _cacheState = snapshot.ranges.isEmpty
          ? SubtitleCacheState.automatic
          : SubtitleCacheState.reused;
      for (final range in _completed) {
        if (_nextMs >= range.start.inMilliseconds &&
            _nextMs < range.end.inMilliseconds) {
          _nextMs = range.end.inMilliseconds;
        }
      }
    } catch (_) {
      if (generation != _generation) return;
      if (_cacheRevision != null) {
        // An earlier read succeeded, so evicted cues relied on the cache.
        _cacheDisabled = true;
        restart();
        return;
      }
      _cacheChecked = true;
      _cacheKey = null;
      _cacheState = SubtitleCacheState.failed;
    }
  }

  Future<void> _releaseForManagement() async {
    final worker = _worker;
    final translator = _translator;
    _worker = null;
    _workerStart = null;
    _translator = null;
    _workerModelPath = null;
    _translatorModelPath = null;
    _translationPreparation = null;
    for (final release in _releases.values) {
      release();
    }
    _releases.clear();
    _prefetched.clear();
    _recentTimings.clear();
    _recognitionTask = null;
    _generation++;
    _cues.clear();
    _partialCue = null;
    _completed.clear();
    _pending = null;
    _stage = SubtitleWorkStage.idle;
    _text = '';
    _original = '';
    phase = SubtitlePhase.missingModels;
    await Future.wait([
      if (worker != null) worker.stop(),
      if (translator != null) translator.dispose(),
    ]);
    if (!_disposed) notifyListeners();
  }

  int _unprocessedAt(int position) {
    for (final range in _completed) {
      if (position >= range.start.inMilliseconds &&
          position < range.end.inMilliseconds) {
        position = range.end.inMilliseconds;
      }
    }
    return position;
  }

  bool get _batch => wholeMedia && !interactive;

  /// Media length of the chunk starting at [start]. Short chunks keep the
  /// first subtitles quick; long ones are about twice as fast per media
  /// second with Whisper. Previews stay within their short runway, and NeMo
  /// (linear cost, one segment per request) keeps short chunks.
  int _chunkLength(int start, InstalledLocalModel speech) {
    final whisper = !speech.localPath.toLowerCase().endsWith(
      SubtitleModelCatalog.nemotronArtifact,
    );
    if (!continuous ||
        !whisper ||
        SubtitleModelCatalog.projectors.containsKey(speech.catalogId)) {
      return shortChunkMs;
    }
    if (_batch || _longChunksLatched) return longChunkMs;
    final runway = start - player.state.position.inMilliseconds;
    return runway >= longChunkRunwayMs ? longChunkMs : shortChunkMs;
  }

  int _chunkEnd(int position, int duration, int length) {
    var end = math.min(duration, position + length);
    for (final range in _completed) {
      if (range.start.inMilliseconds > position) {
        end = math.min(end, range.start.inMilliseconds);
        break;
      }
    }
    return end;
  }

  _RecognitionTask _recognize(
    int generation,
    String source,
    int selected,
    int chunkStart,
    int end,
  ) {
    final start = math.max(0, chunkStart - chunkOverlapMs);
    final hint = player.subtitleAudioLanguageForOrdinal(selected);
    final task = _RecognitionTask(
      generation,
      chunkStart,
      end,
      selected,
      _worker!.request({
        'command': 'transcribe',
        if (_batch) 'batch': true,
        if (SubtitleModelCatalog.usesVad(preferences.speechModel))
          'vad_engine': preferences.vad.name,
        'source': source,
        'start_ms': start,
        'duration_ms': math.max(1000, end - start),
        'audio_track': math.max(0, selected),
        'language': preferences.resolvedSourceLanguage,
        if (preferences.translationModel ==
            SubtitlePreferences.nativeTranslation)
          'translate': true,
        // Two confident detections are reused for this much media time. A
        // whole batch video rarely changes language; a watched one checks
        // again at least every 30 s, or every other long chunk.
        'language_reuse_ms': _batch
            ? batchLanguageReuseMs
            : math.max(30000, 2 * (end - chunkStart)),
        if (hint != null &&
            subtitleSourceLanguagesFor(
              preferences.speechModel,
            ).containsKey(hint))
          'language_hint': hint,
      }),
    );
    _recognitionTask = task;
    return task;
  }

  /// GGUF batch workers can prepare the next chunk in the native decoder
  /// while [recognizing] runs in the separate speech server. Other workers
  /// still have at most one pending request.
  /// Consumption and cache commits still occur in media order so overlaps,
  /// language memory, cancellation and completed ranges retain their meaning.
  void _fillPrefetch(
    int generation,
    int epoch,
    String source,
    int selected,
    InstalledLocalModel speech,
    int end, {
    _RecognitionTask? recognizing,
  }) {
    if (_disposed ||
        generation != _generation ||
        epoch != _epoch ||
        _worker == null ||
        (_recognitionTask?.done == false && _recognitionTask != recognizing) ||
        _prefetched.length >= (_batch ? batchPrefetchChunks : 1)) {
      return;
    }
    final next = _unprocessedAt(_prefetched.lastOrNull?.end ?? end);
    if (!_schedulable(next)) return;
    final task = _recognize(
      generation,
      source,
      selected,
      next,
      _chunkEnd(
        next,
        player.state.duration.inMilliseconds,
        _chunkLength(next, speech),
      ),
    );
    _prefetched.add(task);
    if (_batch) {
      unawaited(
        task.future.then((outcome) {
          // If the consumer already removed this task, it refills the queue
          // itself. A reset also removes every task, invalidating this callback.
          if (outcome.error == null && _prefetched.contains(task)) {
            _fillPrefetch(
              generation,
              epoch,
              source,
              selected,
              speech,
              task.end,
            );
          }
        }),
      );
    }
  }

  void _prepareTranslation(InstalledLocalModel model) {
    if (_translator != null || translateText != null) return;
    final runtime =
        translationPool?.acquire(model) ??
        DedicatedSubtitleTranslator(createTranslator());
    _translator = runtime;
    _translatorModelPath = model.localPath;
    _translationBusy = true;
    _releases[LocalModelPurpose.translation] = models.registerModelUse(
      model.catalogId,
      _releaseForManagement,
    );
    _translationPreparation = runtime
        .prepareModel(model: model)
        .then<(Object, StackTrace)?>(
          (_) {
            if (identical(_translator, runtime)) _translationBusy = false;
            return null;
          },
          onError: (Object error, StackTrace trace) {
            if (identical(_translator, runtime)) _translationBusy = false;
            return (error, trace);
          },
        );
  }

  /// Translates one cue; null once the chunk became stale. A watched video
  /// shows the tokens as they arrive.
  Future<String?> _translateCue(
    InstalledLocalModel translation,
    SubtitleSegmentPart piece,
    String target,
    bool Function() stale, {
    required bool showPartial,
  }) async {
    if (!_batch) {
      return _requestTranslation(
        translation,
        piece,
        target,
        stale,
        showPartial: showPartial,
      );
    }
    if (stale()) return null;
    final key = (translation.localPath, target, piece.text);
    final cached = _recentTranslations.remove(key);
    if (cached != null) {
      _recentTranslations[key] = cached;
      return cached;
    }
    // Share the in-flight request too. Each occurrence still publishes
    // its own cue using the original timestamp and overlap handling.
    final request = _requestTranslation(
      translation,
      piece,
      target,
      stale,
      showPartial: false,
    );
    if (_recentTranslations.length >= 256) {
      _recentTranslations.remove(_recentTranslations.keys.first);
    }
    _recentTranslations[key] = request;
    String? text;
    try {
      text = await request;
      return text;
    } finally {
      if ((text == null || text.isEmpty || stale()) &&
          identical(_recentTranslations[key], request)) {
        _recentTranslations.remove(key);
      }
    }
  }

  Future<String?> _requestTranslation(
    InstalledLocalModel translation,
    SubtitleSegmentPart piece,
    String target,
    bool Function() stale, {
    required bool showPartial,
  }) async {
    final original = piece.text;
    if (translateText != null) {
      _work(SubtitleWorkStage.translating, translation.displayName);
      return translateText!(translation, original, target);
    }
    _work(
      _translator == null || _translationBusy
          ? SubtitleWorkStage.loadingTranslation
          : SubtitleWorkStage.translating,
      translation.displayName,
    );
    _prepareTranslation(translation);
    final preparation = await _translationPreparation;
    if (stale()) return null;
    if (preparation != null) {
      Error.throwWithStackTrace(preparation.$1, preparation.$2);
    }
    _work(SubtitleWorkStage.translating, translation.displayName);
    final output = StringBuffer();
    final translator = _translator!;
    _translationStreams++;
    try {
      // Leaving this loop cancels the HTTP stream, so a seek stops the old
      // request without unloading llama-server.
      await for (final chunk in translator.sendDirectConversationStream(
        model: translation,
        maxTokens: 2048,
        messages: [
          {
            'role': 'user',
            'content':
                'Translate the following text into ${subtitleLanguageEnglishName(target)}. '
                'Output only the translation without explanation.\n$original',
          },
        ],
      )) {
        if (stale()) return null;
        if (chunk == '[STATUS]Ready' || !chunk.startsWith('[STATUS]')) {
          if (_stage != SubtitleWorkStage.translating) {
            _work(SubtitleWorkStage.translating, translation.displayName);
          }
        }
        if (!chunk.startsWith('[STATUS]')) {
          output.write(chunk);
          if (showPartial) {
            _partialCue = LocalSubtitleCue(
              piece.startMs,
              piece.endMs,
              original,
              output.toString().trim(),
            );
          }
        }
      }
    } finally {
      if (identical(_translator, translator) && _translationStreams > 0) {
        _translationStreams--;
      }
    }
    final text = output.toString().trim();
    if (text.isEmpty) throw StateError('Translation returned no text');
    return text;
  }

  /// Translates a chunk's cues over up to [SubtitleTranslationPool.slots]
  /// concurrent requests; llama-server batches them. Results keep cue order.
  Future<List<String>?> _translateConcurrently(
    InstalledLocalModel translation,
    List<SubtitleSegmentPart> pieces,
    String target,
    bool Function() stale, {
    int? available,
  }) async {
    final results = List<String?>.filled(pieces.length, null);
    final lanes = math.max(
      1,
      math.min(available ?? translationPool?.slots ?? 1, pieces.length),
    );
    var next = 0;
    var abandoned = false;
    Future<void> lane() async {
      while (!abandoned && next < pieces.length) {
        final index = next++;
        final text = await _translateCue(
          translation,
          pieces[index],
          target,
          stale,
          showPartial: false,
        );
        if (text == null) {
          abandoned = true;
          return;
        }
        results[index] = text;
      }
    }

    await Future.wait([for (var i = 0; i < lanes; i++) lane()]);
    if (abandoned || stale()) return null;
    return results.cast<String>();
  }

  static List<SubtitleSegmentPart> _layoutPieces(
    List<dynamic> segments,
    int start,
    int end,
    String? previousOriginal,
    int? previousEnd,
  ) {
    final pieces = <SubtitleSegmentPart>[];
    for (final raw in segments) {
      final segment = raw as Map<String, dynamic>;
      var original = (segment['text'] as String).trim();
      var from = (segment['start_ms'] as num).toInt().clamp(start, end);
      final to = (segment['end_ms'] as num).toInt().clamp(from, end);
      if (original.isEmpty || to <= from) continue;
      if (previousEnd != null && from < previousEnd) {
        if (to <= previousEnd) continue;
        original = trimSubtitleOverlap(previousOriginal!, original);
        from = previousEnd;
        if (original.isEmpty) continue;
      }
      previousOriginal = original;
      previousEnd = to;
      pieces.addAll(splitSubtitleSegment(original, from, to));
    }
    return pieces;
  }

  /// Overlap one adjacent translation with the current chunk. Only the
  /// normal consumer publishes cues, advances progress and writes the cache.
  Future<void> _translateAhead(
    _RecognitionTask next,
    InstalledLocalModel model,
    String target,
    SubtitleSegmentPart previous,
    int available,
    bool Function() stale,
  ) async {
    final outcome = await next.future;
    if (outcome.error != null ||
        stale() ||
        _disposed ||
        _prefetched.firstOrNull != next ||
        translationPool?.canLookAhead(model) != true) {
      return;
    }
    final result = outcome.value;
    if ((result['language'] ?? preferences.resolvedSourceLanguage) == target) {
      return;
    }
    final pieces = _layoutPieces(
      result['segments'] as List<dynamic>? ?? const [],
      math.max(0, next.start - chunkOverlapMs),
      next.end,
      previous.text,
      previous.endMs,
    );
    if (pieces.isEmpty) return;
    final watch = Stopwatch()..start();
    final future = _translateConcurrently(
      model,
      pieces,
      target,
      stale,
      available: available,
    ).whenComplete(watch.stop);
    // A discarded task may never be awaited. The original future still
    // propagates any failure when the matching chunk reaches the consumer.
    future.ignore();
    next.translation = (
      model: model.localPath,
      target: target,
      pieces: pieces,
      watch: watch,
      result: future,
    );
  }

  Future<void> _process(int generation) async {
    if (_disposed || _busyGeneration != null || generation != _generation) {
      return;
    }
    final source = player.subtitleSource;
    if (source == null) return;
    if (player.state.duration == Duration.zero) {
      if (player.state.position.inSeconds > 5) {
        phase = SubtitlePhase.failed;
        _stage = SubtitleWorkStage.idle;
        error =
            'This source has no seekable timeline. Live streams are not supported yet.';
        notifyListeners();
      }
      return;
    }
    _busyGeneration = generation;
    final epoch = _epoch;
    // Settings changes and seeks both make this chunk's results unusable.
    bool stale() => generation != _generation || epoch != _epoch;
    final target = preferences.resolvedTarget;
    final chunkCues = <LocalSubtitleCue>[];
    var committed = false;
    try {
      final shutdown = _modelShutdown;
      if (shutdown != null) {
        _work(SubtitleWorkStage.unloadingModels, '');
        await shutdown;
        if (stale() || _disposed) return;
      }
      final selected = await player.subtitleAudioTrackOrdinal();
      if (stale()) return;
      await _readCache(generation, source, selected);
      if (stale()) return;
      final duration = player.state.duration.inMilliseconds;
      _nextMs = _nextWorkStart();
      if (!_schedulable(_nextMs) || _savedSubtitlesSuffice) {
        phase = SubtitlePhase.ready;
        _stage = SubtitleWorkStage.idle;
        _modelName = null;
        _pending = null;
        return;
      }
      final speech = _model(preferences.speechModel, LocalModelPurpose.speech);
      if (speech == null || !await File(speech.localPath).exists()) {
        if (generation != _generation) return;
        phase = SubtitlePhase.missingModels;
        _stage = SubtitleWorkStage.idle;
        _modelName = models
            .catalogEntryFor(preferences.speechModel)
            ?.displayName;
        return;
      }
      if (stale()) return;
      final handoff = playbackModels;
      if (_worker == null && handoff?._waiting != null) {
        await handoff!._resume(this, stale);
        if (stale()) return;
      }
      // Warm the translator beside the speech model. In full players Auto
      // detection usually finds a foreign language, so it is prepared then
      // too; this costs memory when the audio is in the subtitle language.
      // Previews wait for a detected language, as clicking through files
      // would otherwise load and unload translation weights repeatedly.
      if (preferences.needsTranslator &&
          preferences.translationModel != MobileTranslationPacks.id &&
          (continuous || preferences.resolvedSourceLanguage != 'auto') &&
          _translator == null &&
          translateText == null) {
        final model = _model(
          preferences.translationModel,
          LocalModelPurpose.translation,
        );
        if (model != null &&
            await File(model.localPath).exists() &&
            generation == _generation) {
          _prepareTranslation(model);
        }
      }
      if (stale()) return;
      if (_worker == null) {
        phase = SubtitlePhase.loading;
        _work(SubtitleWorkStage.loadingSpeech, speech.displayName);
        final worker = createWorker();
        _worker = worker;
        _workerModelPath = speech.localPath;
        _releases[LocalModelPurpose.speech] = models.registerModelUse(
          speech.catalogId,
          _releaseForManagement,
        );
        final loading = Stopwatch()..start();
        try {
          await (_workerStart = worker.start(speech.localPath));
          _workerLoadMs = loading.elapsedMilliseconds;
        } finally {
          if (identical(_worker, worker)) _workerStart = null;
        }
      }
      if (stale()) return;
      // Model startup can finish after playback has moved on. Keep the warm
      // model and start where the user is, without decoding expired chunks.
      _nextMs = _nextWorkStart();
      if (!_schedulable(_nextMs)) {
        phase = SubtitlePhase.ready;
        _stage = SubtitleWorkStage.idle;
        _pending = null;
        return;
      }
      final chunkStart = _nextMs;
      final key = _cacheKey;
      if (cache != null &&
          key != null &&
          _cacheRevision != null &&
          chunkStart > 0 &&
          !_cues.any(
            (c) => c.endMs > chunkStart - 10000 && c.startMs < chunkStart,
          )) {
        // A backfill chunk starts far from the playhead window.
        try {
          final before = await cache!.readWindow(
            key,
            _cacheRevision!,
            math.max(0, chunkStart - 10000),
            chunkStart,
          );
          if (stale()) return;
          if (before.isNotEmpty) _mergeCues(before);
        } catch (_) {
          // Overlap trimming is best effort; the chunk itself still runs.
        }
      }
      final start = math.max(0, _nextMs - chunkOverlapMs);
      // The chunk length depends on the playhead, which moves while the
      // prefetched request waits. Keep its end when its range is still
      // unprocessed: a mismatch would discard work the worker already did.
      final queued = _prefetched.firstOrNull;
      final reusable =
          queued != null &&
          queued.generation == generation &&
          queued.start == chunkStart &&
          queued.track == selected &&
          queued.end ==
              _chunkEnd(chunkStart, duration, queued.end - chunkStart);
      if (reusable) {
        _prefetched.removeAt(0);
      } else {
        _prefetched.clear();
        // A changed cache may invalidate a queued range. Don't start another
        // batch request before the old native request has actually finished.
        final active = _recognitionTask;
        if (_batch && active != null && !active.done) {
          await active.future;
          if (stale() || _disposed) return;
        }
      }
      final end = reusable
          ? queued.end
          : _chunkEnd(chunkStart, duration, _chunkLength(chunkStart, speech));
      _pending = SubtitleTimeRange(
        Duration(milliseconds: chunkStart),
        Duration(milliseconds: end),
      );
      phase = SubtitlePhase.processing;
      _work(SubtitleWorkStage.recognizing, speech.displayName);
      final task = reusable
          ? queued
          : _recognize(generation, source, selected, chunkStart, end);
      if (_batch &&
          SubtitleModelCatalog.projectors.containsKey(speech.catalogId)) {
        _fillPrefetch(
          generation,
          epoch,
          source,
          selected,
          speech,
          end,
          recognizing: task,
        );
      }
      final result = (await task.future).value;
      final measured = task.elapsedMs;
      if (measured != null) {
        final length = task.end - task.start;
        final rate = measured / math.max(1, length);
        final previous = _recognitionRate;
        _recognitionRate = previous == null ? rate : previous * .7 + rate * .3;
        // Judge short chunks by their own measurement: the smoothed rate
        // drops once long chunks run and would flip back to short ones.
        if (length <= shortChunkMs && rate > slowShortChunkRate) {
          _longChunksLatched = true;
        }
      }
      if (stale()) return;
      final language =
          result['language'] as String? ?? preferences.resolvedSourceLanguage;
      _detectedLanguage = language;
      final segments = result['segments'] as List<dynamic>? ?? [];
      final needsTranslation =
          segments.isNotEmpty &&
          language != target &&
          target != SubtitlePreferences.original &&
          preferences.translationModel != SubtitlePreferences.nativeTranslation;
      final translation = _model(
        preferences.translationModel,
        LocalModelPurpose.translation,
      );
      final light =
          needsTranslation &&
          preferences.mobile &&
          preferences.translationModel == MobileTranslationPacks.id;
      String? missingPack;
      if (light) {
        final packs = MobileTranslationPacks.instance;
        await packs.refresh();
        if (stale()) return;
        if (packs.loadError != null) throw StateError(packs.loadError!);
        final requiredPacks = MobileTranslationPacks.requiredFor(
          language,
          target,
        );
        if (language == 'auto' || !packs.available.containsAll(requiredPacks)) {
          throw UnsupportedError('Google ML Kit: $language → $target');
        }
        missingPack = requiredPacks.difference(packs.installed).firstOrNull;
      }
      if (missingPack != null ||
          (needsTranslation &&
              !light &&
              (translation == null ||
                  !await File(translation.localPath).exists()))) {
        if (stale()) return;
        phase = SubtitlePhase.missingModels;
        _stage = SubtitleWorkStage.idle;
        _pending = null;
        _modelName = missingPack != null
            ? '${MobileTranslationPacks.name} · ${subtitleLanguageEnglishName(missingPack)}'
            : models.catalogEntryFor(preferences.translationModel)?.displayName;
        notifyListeners();
        return;
      }
      if (stale()) return;
      _fillPrefetch(generation, epoch, source, selected, speech, end);
      LocalSubtitleCue? previous;
      for (final cue in _cues) {
        if (cue.startMs < chunkStart &&
            (previous == null || cue.endMs > previous.endMs)) {
          previous = cue;
        }
      }
      final pieces = _layoutPieces(
        segments,
        start,
        end,
        previous?.original,
        previous?.endMs,
      );
      final translate = needsTranslation && translation != null;
      final prepared = task.translation;
      final reuseTranslation =
          translate &&
          prepared != null &&
          prepared.model == translation.localPath &&
          prepared.target == target &&
          listEquals(prepared.pieces, pieces);
      final translationWatch = (light || translate) && pieces.isNotEmpty
          ? (reuseTranslation ? prepared.watch : (Stopwatch()..start()))
          : null;
      void publish(SubtitleSegmentPart piece, String text) {
        final cue = LocalSubtitleCue(
          piece.startMs,
          piece.endMs,
          piece.text,
          text,
        );
        _partialCue = null;
        chunkCues.add(cue);
        // Publish complete translated cues immediately; the timeline and DB
        // commit still wait for the whole chunk to finish successfully.
        _cues.add(cue);
      }

      final pool = translationPool;
      final next = _prefetched.firstOrNull;
      if (_batch &&
          translate &&
          pieces.isNotEmpty &&
          next != null &&
          next.start == end &&
          pool != null &&
          pieces.length < pool.slots &&
          pool.canLookAhead(translation)) {
        // Preparation is optional. Invalid recognition data will be
        // validated by the regular consumer on the next iteration.
        _translateAhead(
          next,
          translation,
          target,
          pieces.last,
          pool.slots - pieces.length,
          stale,
        ).ignore();
      }
      if (light) {
        final worker = _worker as MobileSubtitleWorker;
        _work(SubtitleWorkStage.translating, MobileTranslationPacks.name);
        for (final piece in pieces) {
          if (stale()) return;
          final text = await worker.translateCue(piece.text, language, target);
          if (stale()) return;
          publish(piece, text);
        }
      } else if (translate &&
          !interactive &&
          (reuseTranslation || pieces.length > 1)) {
        // Nobody watches a batch job: use the shared server's parallel
        // slots instead of translating one line at a time.
        final texts = reuseTranslation
            ? await prepared.result
            : await _translateConcurrently(translation, pieces, target, stale);
        if (texts == null || stale()) return;
        for (var i = 0; i < pieces.length; i++) {
          publish(pieces[i], texts[i]);
        }
      } else {
        for (final piece in pieces) {
          if (stale()) return;
          final text = translate
              ? await _translateCue(
                  translation,
                  piece,
                  target,
                  stale,
                  showPartial: true,
                )
              : piece.text;
          if (text == null || stale()) return;
          publish(piece, text);
        }
      }
      translationWatch?.stop();
      // Every segment is finished: a seek arriving now must not discard it.
      if (generation != _generation) return;
      // The last missing chunk can be a backfill after a seek.
      final finishesVideo =
          continuous &&
          _unprocessedAt(0) == chunkStart &&
          _unprocessedAt(end) >= duration;
      final mode = preferences.fileMode;
      final exportSource = player.subtitleCacheSource;
      Duration? cacheElapsed;
      if (cache != null && _cacheKey != null && _cacheRevision != null) {
        try {
          final saving = Stopwatch()..start();
          final saved = await cache!.save(
            _cacheKey!,
            _cacheRevision!,
            chunkStart,
            end,
            chunkCues,
          );
          cacheElapsed = saving.elapsed;
          if (generation != _generation) {
            // The final transaction can outlive the player. Only finish
            // this export for a close, never for a superseded generation.
            if (saved &&
                generation == _closedGeneration &&
                finishesVideo &&
                mode.writesAutomatically &&
                mode == preferences.fileMode &&
                target == exportLanguage) {
              // The player may already have opened the next playlist item.
              final cues = await cache!.readWindow(
                _cacheKey!,
                _cacheRevision!,
                0,
                duration + 1,
              );
              await _writeSidecar(
                mode,
                generation,
                exportSource,
                savedCues: cues,
              );
            }
            return;
          }
          if (!saved) {
            restart();
            return;
          }
          _cacheChunkCount++;
          _cacheState = SubtitleCacheState.saved;
        } catch (_) {
          if (generation != _generation) return;
          // Saved cues outside the playhead window were evicted from memory
          // and can no longer be read back; regenerate without the cache.
          _cacheDisabled = true;
          restart();
          return;
        }
      }
      // The chunk's range was recognized even if a seek arrived during the
      // cache write; its cues are complete and remain valid.
      committed = true;
      _recentTimings.add(
        SubtitleChunkTiming.fromWorker(
          mediaMs: end - chunkStart,
          result: result,
          translation: translationWatch?.elapsed,
          cache: cacheElapsed,
        ),
      );
      if (_recentTimings.length > 16) _recentTimings.removeAt(0);
      _committedThisGeneration = true;
      _cues.sort((a, b) => a.startMs.compareTo(b.startMs));
      // Publish 100% only after the automatic file write has settled.
      if (finishesVideo &&
          preferences.fileMode.writesAutomatically &&
          duration == player.state.duration.inMilliseconds) {
        await _checkExport(finishing: true);
        if (_disposed || generation != _generation) return;
      }
      _markProcessed(chunkStart, end);
      if (epoch == _epoch) _nextMs = end;
      _pending = null;
      _stage = SubtitleWorkStage.idle;
      _trimCues();
      phase = SubtitlePhase.ready;
    } catch (e) {
      // A seek may have stopped the worker under this chunk; that is not a
      // failure of the subtitle pipeline.
      if (generation == _generation && epoch == _epoch && !_disposed) {
        phase = SubtitlePhase.failed;
        _stage = SubtitleWorkStage.idle;
        _pending = null;
        error = e.toString();
        _partialCue = null;
        _dropWorker();
        _dropTranslator();
        _prefetched.clear();
      }
    } finally {
      // An abandoned chunk is redone later; keeping its partial cues would
      // duplicate them when the range is recognized again.
      if (!committed && chunkCues.isNotEmpty) {
        _cues.removeWhere(chunkCues.contains);
      }
      if (_busyGeneration == generation) _busyGeneration = null;
      if (!_disposed && generation == _generation) unawaited(_checkExport());
      if (!_disposed && interactive) _updateCaption(_displayPosition);
      if (!_disposed) notifyListeners();
      // Fill the runway without an extra 100–200 ms polling gap per chunk.
      if (_needsWork) scheduleMicrotask(_drive);
    }
  }

  @override
  void dispose({bool keepModels = true}) {
    _closedGeneration = _generation;
    _prefetched.clear();
    _reportActivity();
    _generation++;
    _timer?.cancel();
    displayDelayMs.dispose();
    _refreshTimer?.cancel();
    _seekDebounce?.cancel();
    preferences.removeListener(_preferencesChanged);
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    for (final release in _releases.values) {
      release();
    }
    final worker = _worker;
    final translator = _translator;
    if (!keepModels) unawaited(playbackModels?._clear());
    if (keepModels && playbackModels?._save(this) == true) {
      _worker = null;
      _translator = null;
    } else {
      if (worker != null) unawaited(worker.stop());
      if (translator != null) unawaited(translator.dispose());
    }
    super.dispose();
  }
}

class _RecognitionTask {
  ({
    String model,
    String target,
    List<SubtitleSegmentPart> pieces,
    Stopwatch watch,
    Future<List<String>?> result,
  })?
  translation;
  final int generation, start, end, track;
  bool done = false;

  /// Native time for a successful request, used to decide whether a seek
  /// waits for it or reloads the worker.
  int? elapsedMs;
  final _watch = Stopwatch()..start();
  int get runningMs => _watch.elapsedMilliseconds;
  late final Future<_RecognitionOutcome> future;
  _RecognitionTask(
    this.generation,
    this.start,
    this.end,
    this.track,
    Future<Map<String, dynamic>> request,
  ) {
    final watch = _watch;
    // A discarded prefetch must absorb cancellation errors until consumed.
    future = request.then(
      (value) {
        done = true;
        elapsedMs = watch.elapsedMilliseconds;
        return _RecognitionOutcome(value, null, null);
      },
      onError: (Object error, StackTrace trace) {
        done = true;
        return _RecognitionOutcome(null, error, trace);
      },
    );
  }
}

class _RecognitionOutcome {
  final Map<String, dynamic>? _value;
  final Object? error;
  final StackTrace? trace;
  const _RecognitionOutcome(this._value, this.error, this.trace);
  Map<String, dynamic> get value {
    if (error != null) Error.throwWithStackTrace(error!, trace!);
    return _value!;
  }
}

/// Remove a repeated suffix/prefix from overlapping recognition windows.
/// Word boundaries keep English/Vietnamese matches from eating word fragments;
/// unspaced CJK text uses character overlap instead.
String trimSubtitleOverlap(String previous, String next) {
  final words = RegExp(r'\S+').allMatches(next).toList();
  final previousWords = previous.split(RegExp(r'\s+'));
  String key(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'[.,!?;:，。！？、]'), '');
  for (
    var count = math.min(words.length, previousWords.length);
    count > 0;
    count--
  ) {
    final tail = previousWords
        .sublist(previousWords.length - count)
        .map(key)
        .join(' ');
    final head = words.take(count).map((m) => key(m.group(0)!)).join(' ');
    if (tail.isNotEmpty && tail == head) {
      return next.substring(words[count - 1].end).trimLeft();
    }
  }
  if (!previous.contains(' ') && !next.contains(' ')) {
    for (
      var n = math.min(128, math.min(previous.length, next.length));
      n > 0;
      n--
    ) {
      if (previous.endsWith(next.substring(0, n))) return next.substring(n);
    }
  }
  return next;
}

/// A recognized segment, or part of one, before translation.
typedef SubtitleSegmentPart = ({int startMs, int endMs, String text});

/// Splits a long segment (over [maxMs] and [minChars] visible characters)
/// into readable cues at sentence ends, or at clause marks when it is a
/// single sentence. Parts are timed by their share of the characters; long
/// Whisper chunks can return 10 s segments. Short text, or text without
/// such boundaries, stays one cue.
List<SubtitleSegmentPart> splitSubtitleSegment(
  String text,
  int startMs,
  int endMs, {
  int maxMs = 7000,
  int minChars = 32,
}) {
  final whole = [(startMs: startMs, endMs: endMs, text: text)];
  final span = endMs - startMs;
  if (span <= maxMs || text.replaceAll(_space, '').length <= minChars) {
    return whole;
  }
  var pieces = _subtitlePieces(text, '。！？', '.!?…');
  if (pieces.length < 2) pieces = _subtitlePieces(text, '，、；', ',;:');
  if (pieces.length < 2) return whole;
  final weights = [
    for (final piece in pieces)
      math.max(1, piece.replaceAll(_space, '').length),
  ];
  final total = weights.fold<int>(0, (sum, weight) => sum + weight);
  final parts = <SubtitleSegmentPart>[];
  var group = StringBuffer();
  var groupWeight = 0, consumed = 0, groupStart = startMs;
  for (var i = 0; i < pieces.length; i++) {
    if (groupWeight > 0 && (groupWeight + weights[i]) * span / total > maxMs) {
      consumed += groupWeight;
      final boundary = startMs + (span * consumed / total).round();
      parts.add((startMs: groupStart, endMs: boundary, text: '$group'.trim()));
      groupStart = boundary;
      group = StringBuffer();
      groupWeight = 0;
    }
    group.write(pieces[i]);
    groupWeight += weights[i];
  }
  parts.add((startMs: groupStart, endMs: endMs, text: '$group'.trim()));
  return parts;
}

final _space = RegExp(r'\s');
const _closingMarks = '"\'”’」』）)]】';

/// Pieces of [text] ending after a mark: CJK marks always end a piece, the
/// others only before whitespace (so "3.5" or "e.g" stay intact).
List<String> _subtitlePieces(String text, String cjkMarks, String spacedMarks) {
  final pieces = <String>[];
  var from = 0;
  for (var i = 0; i < text.length; i++) {
    final mark = text[i];
    final cjk = cjkMarks.contains(mark);
    if (!cjk && !spacedMarks.contains(mark)) continue;
    var end = i + 1;
    while (end < text.length && _closingMarks.contains(text[end])) {
      end++;
    }
    if (!cjk && end < text.length && !_space.hasMatch(text[end])) continue;
    while (end < text.length && _space.hasMatch(text[end])) {
      end++;
    }
    pieces.add(text.substring(from, end));
    from = end;
    i = end - 1;
  }
  if (from < text.length) pieces.add(text.substring(from));
  return pieces.where((piece) => piece.trim().isNotEmpty).toList();
}

/// One automatic sidecar outcome for the player to announce.
class SubtitleExportNotice {
  final String? path;
  final Object? error;

  /// The source is an http/SMB proxy; its folder cannot be written.
  final bool localOnly;
  const SubtitleExportNotice({this.path, this.error, this.localOnly = false});
}
