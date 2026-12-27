part of 'local_subtitle_session.dart';

/// Bridges the gap between two file-keyed players in one window. A file
/// with complete cached subtitles may never ask for the models.
class PlaybackSubtitleModels {
  final _processes = <Process>{};

  Iterable<int> get processIds => _processes.map((process) => process.pid);

  void _trackProcess(Process process) {
    _processes.add(process);
    unawaited(process.exitCode.then<void>((_) => _processes.remove(process)));
  }

  _WaitingModels? _waiting;
  bool _closed = false;

  bool _save(LocalSubtitleSession session) {
    final worker = session._worker;
    if (_closed ||
        worker == null ||
        !session.interactive ||
        !session.continuous ||
        session.translationPool != null ||
        !session.preferences.enabled) {
      return false;
    }
    unawaited(_clear());
    final waiting = _waiting = _WaitingModels(session, worker);
    waiting.expiry = Timer(
      const Duration(seconds: 30),
      () => unawaited(_clear()),
    );
    for (final id in [
      session.preferences.speechModel,
      if (waiting.translator != null) session.preferences.translationModel,
    ]) {
      waiting.unregister.add(session.models.registerModelUse(id, _clear));
    }
    return true;
  }

  Future<void> _resume(
    LocalSubtitleSession session,
    bool Function() stale,
  ) async {
    final waiting = _waiting;
    if (waiting == null) return;
    if (waiting.models != session.models ||
        waiting.signature != session._modelsSnapshot ||
        waiting.settings != session._settingsSnapshot) {
      await _clear();
      return;
    }
    final ready = await waiting.ready;
    // A third file, a seek, or model management can win while we wait.
    if (stale() || _waiting != waiting) return;
    _detach(waiting);
    final preferences = session.preferences;
    if (ready) {
      session._worker = waiting.worker;
      session._workerModelPath = waiting.speechPath;
      session._workerLoadMs = waiting.loadMs;
      session._releases[LocalModelPurpose.speech] = session.models
          .registerModelUse(
            preferences.speechModel,
            session._releaseForManagement,
          );
    }
    final translator = waiting.translator;
    if (translator != null) {
      session._translator = translator;
      session._translatorModelPath = waiting.translationPath;
      session._translationPreparation = waiting.preparation;
      session._translationBusy = waiting.preparing;
      if (waiting.preparing) {
        unawaited(
          waiting.preparation!.then((_) {
            if (session._translator == translator) {
              session._translationBusy = false;
            }
          }),
        );
      }
      session._releases[LocalModelPurpose.translation] = session.models
          .registerModelUse(
            preferences.translationModel,
            session._releaseForManagement,
          );
    }
  }

  void _detach(_WaitingModels waiting) {
    _waiting = null;
    waiting.expiry.cancel();
    for (final unregister in waiting.unregister) {
      unregister();
    }
  }

  Future<void> _clear() async {
    final waiting = _waiting;
    if (waiting == null) return;
    _detach(waiting);
    await Future.wait([waiting.worker.stop(), ?waiting.translator?.dispose()]);
  }

  Future<void> dispose() {
    _closed = true;
    return _clear();
  }
}

class _WaitingModels {
  final LocalAiAdvisorService models;
  final String signature, settings;
  final SubtitleWorker worker;
  final String? speechPath, translationPath;
  final int? loadMs;
  final SubtitleTranslator? translator;
  final Future<(Object, StackTrace)?>? preparation;
  final bool preparing;
  final Future<bool> ready;
  late final Timer expiry;
  final unregister = <void Function()>[];

  _WaitingModels(LocalSubtitleSession session, this.worker)
    : models = session.models,
      signature = session._modelsSnapshot,
      settings = session._settingsSnapshot,
      speechPath = session._workerModelPath,
      loadMs = session._workerLoadMs,
      translator = session._translator,
      translationPath = session._translatorModelPath,
      preparation = session._translationPreparation,
      preparing = session._translationBusy,
      ready = _resetInput(
        worker,
        session._workerStart,
        session._recognitionTask,
      );

  // Never queue the next source behind a stuck request. Only the native
  // weights survive. The old decoder, language hint and result stay behind.
  static Future<bool> _resetInput(
    SubtitleWorker worker,
    Future<void>? start,
    _RecognitionTask? task,
  ) async {
    try {
      if (start != null) {
        await start;
      } else {
        const timeout = Duration(seconds: 5);
        if (task != null) {
          final outcome = await task.future.timeout(timeout);
          if (outcome.error != null) throw outcome.error!;
        }
        await worker.releaseInput().timeout(timeout);
      }
      return true;
    } catch (_) {
      await worker.stop();
      return false;
    }
  }
}
