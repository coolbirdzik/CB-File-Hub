import 'dart:async';
import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/local_ai/local_ai_advisor_model.dart';
import '../../services/disk_cleaner/cleaner_models.dart';
import '../../utils/app_logger.dart';
import 'gguf_llama_cpp_runtime.dart';
import 'subtitle_model_catalog.dart';
import 'speech_runtime.dart';
import '../../helpers/core/file_hash.dart';
import 'litert_lm_runtime.dart';

/// Manages local AI advisor state: HF token storage, model catalog caching,
/// model downloads, and on-device advisory inference.
///
/// Keeps token in secure storage, catalog and installed-model metadata in
/// SharedPreferences, and delegates inference to a runtime adapter.
class LocalAiAdvisorService {
  static const String _hfTokenKey = 'local_ai_hf_token';
  static const String _catalogCacheKey = 'local_ai_catalog_cache';
  static const String _installedModelsKey = 'local_ai_installed_models';
  static const String _selectedModelIdKey = 'local_ai_selected_model_id';
  static const String _maxTokensKey = 'local_ai_max_tokens';
  static const String _modelStorageDirKey = 'local_ai_model_storage_dir';
  static const String _chatGuideShownKey = 'local_ai_chat_guide_shown';

  final _modelUsers = <String, Set<Future<void> Function()>>{};

  void Function() registerModelUse(String id, Future<void> Function() release) {
    (_modelUsers[id] ??= {}).add(release);
    return () => _modelUsers[id]?.remove(release);
  }

  Future<void> _releaseModelUsers(String id) async {
    for (final release
        in _modelUsers[id]?.toList() ?? <Future<void> Function()>[]) {
      await release();
    }
  }

  final _installedModelsController = StreamController<void>.broadcast();
  late String? _installedSnapshot = _prefs.getString(_installedModelsKey);

  Future<void> refreshInstalledModels() async {
    final before = _installedSnapshot;
    await _prefs.reload();
    _installedSnapshot = _prefs.getString(_installedModelsKey);
    if (before != _installedSnapshot && !_installedModelsController.isClosed) {
      _installedModelsController.add(null);
    }
  }

  /// Fires after a model is installed, uninstalled or moved, so open chats can
  /// offer it without being recreated.
  Stream<void> get onInstalledModelsChanged =>
      _installedModelsController.stream;

  /// Allowed range for the configurable context window (in tokens).
  ///
  /// Current LiteRT-LM local models support large context windows. We default
  /// to a comfortable middle ground so typical prompts (system prompt + file
  /// context) fit without exhausting memory on lower-end machines.
  static const int minContextTokens = 1024;
  static const int maxContextTokens = 32768;

  /// The agent's system prompt alone is ~2,000 tokens and one tool page up
  /// to ~3,500, so 4,096 overflowed after the first search. Qwen3.5-4B needs
  /// ~400 MB more at 16K than at 4K; 8K is a safe middle for every catalog
  /// model.
  static const int defaultContextTokens = 8192;

  final FlutterSecureStorage _secureStorage;
  final SharedPreferences _prefs;
  final http.Client _httpClient;
  final Future<Directory> Function() _documentsDirectoryProvider;
  final LocalAiChatRuntime _chatRuntime;
  final LocalAiChatRuntime _ggufChatRuntime;

  static const List<HuggingFaceModelEntry> _curatedModels = [
    HuggingFaceModelEntry(
      id: 'unsloth/Qwen3.5-4B-GGUF',
      displayName: 'Qwen3.5 4B · Q4_K_M',
      description:
          'Recommended for file tools and Vietnamese chat. '
          'Thinking enabled; needs more memory than 2B. Text only in this app.',
      sizeBytes: 2740937888,
      license: 'Apache 2.0',
      artifactFileName: 'Qwen3.5-4B-Q4_K_M.gguf',
    ),
    HuggingFaceModelEntry(
      id: 'unsloth/Qwen3.5-2B-GGUF',
      displayName: 'Qwen3.5 2B · Q4_K_M',
      description:
          'Compact, direct-answer option for simple file tasks. Download: 1.28 GB. '
          'Tag lookup and multi-step tool requests can be less reliable than 4B.',
      sizeBytes: 1280835840,
      license: 'Apache 2.0',
      artifactFileName: 'Qwen3.5-2B-Q4_K_M.gguf',
    ),
    HuggingFaceModelEntry(
      id: 'unsloth/Qwen3-4B-Instruct-2507-GGUF',
      displayName: 'Qwen3 4B Instruct 2507 · Q4_K_M',
      description:
          'Direct answers without a thinking phase. A multilingual option for '
          'instruction following and file tools when you prefer less waiting.',
      sizeBytes: 2497281120,
      license: 'Apache 2.0',
      artifactFileName: 'Qwen3-4B-Instruct-2507-Q4_K_M.gguf',
    ),
    HuggingFaceModelEntry(
      id: 'unsloth/Qwen3-0.6B-GGUF',
      displayName: 'Qwen3 0.6B GGUF Q4_K_M',
      description:
          'Smallest Qwen download for basic chat. Complex tool workflows are '
          'better suited to the recommended 4B model.',
      sizeBytes: 396705472,
      license: 'Apache 2.0',
      compatible: true,
      artifactFileName: 'Qwen3-0.6B-Q4_K_M.gguf',
    ),
    HuggingFaceModelEntry(
      id: 'ggml-org/Qwen3-1.7B-GGUF',
      displayName: 'Qwen3 1.7B GGUF Q4_K_M',
      description:
          'Previous lightweight Qwen option with thinking and multilingual chat. '
          'Qwen3.5 2B offers direct answers at a similar download size; choose 4B for tools.',
      sizeBytes: 1282439264,
      license: 'Apache 2.0',
      compatible: true,
      artifactFileName: 'Qwen3-1.7B-Q4_K_M.gguf',
    ),
    // Appended after the 4B pick so pinnedModel stays Qwen3.5 4B.
    // Verified against HF LFS metadata on 2026-12-12.
    HuggingFaceModelEntry(
      id: 'unsloth/Qwen3.5-9B-GGUF',
      displayName: 'Qwen3.5 9B · Q4_K_M',
      description:
          'Largest local option: same family as the recommended 4B with '
          'stronger reasoning for multi-step file tools. For PCs with 16 GB of RAM.',
      sizeBytes: 5680522464,
      license: 'Apache 2.0',
      artifactFileName: 'Qwen3.5-9B-Q4_K_M.gguf',
    ),
    // LiteRT-LM bundles run on the GPU on phones (OpenCL / Metal) and are the
    // only kind iOS can run. Sizes verified against HF on 2026-10-23.
    HuggingFaceModelEntry(
      id: 'litert-community/gemma-4-E2B-it-litert-lm',
      displayName: 'Gemma 4 E2B',
      description:
          'Recommended on phones: fast on the GPU, follows file tools well and '
          'speaks Vietnamese. Needs about 2 GB of free memory.',
      sizeBytes: 2588147712,
      license: 'Apache 2.0',
      artifactFileName: 'gemma-4-E2B-it.litertlm',
    ),
    HuggingFaceModelEntry(
      id: 'litert-community/gemma-4-E4B-it-litert-lm',
      displayName: 'Gemma 4 E4B',
      description:
          'Stronger Gemma 4 for multi-step tasks; slower, for phones with 8 GB '
          'of RAM or more.',
      sizeBytes: 3659530240,
      license: 'Apache 2.0',
      artifactFileName: 'gemma-4-E4B-it.litertlm',
    ),
    HuggingFaceModelEntry(
      id: 'litert-community/Qwen3-1.7B',
      displayName: 'Qwen3 1.7B',
      description:
          'Light LiteRT-LM model for older phones. Simple searches work; '
          'multi-step tool requests are less reliable than Gemma 4.',
      sizeBytes: 977184032,
      license: 'Apache 2.0',
      artifactFileName: 'Qwen3-1.7B_dynamic_wi4b32_afp32.litertlm',
    ),
    HuggingFaceModelEntry(
      id: 'litert-community/Qwen3.5-0.8B',
      displayName: 'Qwen3.5 0.8B',
      description:
          'Smallest download for basic chat on low-memory phones. Not suited '
          'to file tool workflows.',
      sizeBytes: 964566992,
      license: 'Apache 2.0',
      artifactFileName: 'Qwen3.5-0.8B_int8.litertlm',
    ),
    // Artifact names/sizes verified against HF on 2026-09-06. Selection notes:
    // docs/research/2026-09-06-small-local-agent-models.md (workspace root).
  ];

  LocalAiAdvisorService({
    FlutterSecureStorage? secureStorage,
    http.Client? httpClient,
    Future<Directory> Function()? documentsDirectoryProvider,
    LocalAiChatRuntime? chatRuntime,
    LocalAiChatRuntime? ggufChatRuntime,
    required this._prefs,
  }) : _secureStorage =
           secureStorage ??
           const FlutterSecureStorage(
             mOptions: MacOsOptions(usesDataProtectionKeychain: false),
           ),
       _httpClient = httpClient ?? http.Client(),
       _chatRuntime = chatRuntime ?? LiteRtLmLocalAiChatRuntime(),
       _ggufChatRuntime = ggufChatRuntime ?? GgufLlamaCppLocalAiChatRuntime(),
       _documentsDirectoryProvider =
           documentsDirectoryProvider ?? getApplicationDocumentsDirectory;

  /// Models offered on this platform. iOS cannot start llama-server, so it
  /// gets LiteRT-LM bundles only; Android lists them before its CPU-only GGUF.
  static List<HuggingFaceModelEntry> get _curatedCatalog {
    // The pinned LiteRT runtime has no macOS Intel binary. The Intel package
    // retains llama.cpp and its matching model catalog instead.
    if (Platform.isMacOS && Abi.current() == Abi.macosX64) {
      return _curatedModels
          .where((entry) => entry.artifactFileName.endsWith('.gguf'))
          .toList();
    }
    if (!(Platform.isAndroid || Platform.isIOS)) return _curatedModels;
    bool liteRt(HuggingFaceModelEntry e) =>
        e.artifactFileName.endsWith('.litertlm');
    return [
      ..._curatedModels.where(liteRt),
      if (Platform.isAndroid) ..._curatedModels.where((e) => !liteRt(e)),
    ];
  }

  /// Windows uses bundled llama.cpp; LiteRT-LM (GPU) everywhere else.
  HuggingFaceModelEntry get pinnedModel => _curatedCatalog.firstWhere(
    (model) =>
        model.compatible &&
        model.artifactFileName.endsWith(
          Platform.isWindows ||
                  (Platform.isMacOS && Abi.current() == Abi.macosX64)
              ? '.gguf'
              : '.litertlm',
        ),
  );

  /// Returns the catalog entry matching [catalogId], or the pinned entry's
  /// match, falling back to null when unknown.
  HuggingFaceModelEntry? catalogEntryFor(String catalogId) {
    for (final entry in [..._curatedModels, ...SubtitleModelCatalog.entries]) {
      if (entry.id == catalogId) return entry;
    }
    for (final entry in _getCachedCatalog()) {
      if (entry.id == catalogId) return entry;
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // HF Token management (secure storage)
  // ---------------------------------------------------------------------------

  /// Returns the stored Hugging Face token, or null if none is set.
  Future<String?> getHuggingFaceToken() async {
    try {
      return await _secureStorage.read(key: _hfTokenKey);
    } catch (e) {
      AppLogger.warning('[LocalAI] Failed to read HF token', error: e);
      return null;
    }
  }

  /// Stores the Hugging Face token securely.
  Future<void> setHuggingFaceToken(String token) async {
    try {
      await _secureStorage.write(key: _hfTokenKey, value: token);
      AppLogger.info('[LocalAI] HF token stored securely');
    } catch (e) {
      AppLogger.error('[LocalAI] Failed to store HF token', error: e);
      rethrow;
    }
  }

  /// Clears the stored Hugging Face token.
  Future<void> clearHuggingFaceToken() async {
    try {
      await _secureStorage.delete(key: _hfTokenKey);
      AppLogger.info('[LocalAI] HF token cleared');
    } catch (e) {
      AppLogger.warning('[LocalAI] Failed to clear HF token', error: e);
    }
  }

  // ---------------------------------------------------------------------------
  // Model catalog (cached in SharedPreferences)
  // ---------------------------------------------------------------------------

  /// Fetches the model catalog from Hugging Face API, or returns cached results.
  ///
  /// Always includes curated local agent recommendations at the top.
  /// For public models, API token is optional.
  Future<List<HuggingFaceModelEntry>> fetchModelCatalog({
    bool forceRefresh = false,
    bool includeSubtitleModels = false,
  }) async {
    if (!forceRefresh) {
      final cached = _getCachedCatalog();
      if (cached.isNotEmpty) {
        return _mergeCuratedCatalog(
          cached,
          includeSubtitleModels: includeSubtitleModels,
        );
      }
    }

    final token = await getHuggingFaceToken();
    // Token is optional for public models - we can still browse and download

    try {
      final fetched = await _fetchFromHuggingFace(token);
      await _cacheCatalog(fetched);
      return _mergeCuratedCatalog(
        fetched,
        includeSubtitleModels: includeSubtitleModels,
      );
    } catch (e) {
      AppLogger.error('[LocalAI] Failed to fetch HF catalog', error: e);
      // Fall back to cached + curated recommendations.
      final cached = _getCachedCatalog();
      return _mergeCuratedCatalog(
        cached,
        includeSubtitleModels: includeSubtitleModels,
      );
    }
  }

  Future<List<HuggingFaceModelEntry>> _fetchFromHuggingFace(
    String? token,
  ) async {
    // Stub: In a real implementation, query https://huggingface.co/api/models
    // with filters for compatible mobile/local agent artifacts.
    // Token is optional for public models - pass it in Authorization header if available.
    //
    // For now, return an empty list so curated recommendations are stable.
    AppLogger.debug('[LocalAI] HF API fetch stub (returns empty)');
    return [];
  }

  List<HuggingFaceModelEntry> _mergeCuratedCatalog(
    List<HuggingFaceModelEntry> entries, {
    bool includeSubtitleModels = false,
  }) {
    final curatedIds = _curatedModels.map((entry) => entry.id).toSet();
    return [
      ..._curatedCatalog,
      if (includeSubtitleModels &&
          (Platform.isWindows || Platform.isLinux || Platform.isMacOS))
        ...SubtitleModelCatalog.availableEntries,
      ...entries.where((entry) => !curatedIds.contains(entry.id)),
    ];
  }

  List<HuggingFaceModelEntry> _getCachedCatalog() {
    final json = _prefs.getString(_catalogCacheKey);
    if (json == null) return [];
    try {
      final list = jsonDecode(json) as List<dynamic>;
      return list
          .map((e) => HuggingFaceModelEntry.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      AppLogger.warning('[LocalAI] Failed to parse cached catalog', error: e);
      return [];
    }
  }

  Future<void> _cacheCatalog(List<HuggingFaceModelEntry> entries) async {
    try {
      final json = jsonEncode(entries.map((e) => e.toJson()).toList());
      await _prefs.setString(_catalogCacheKey, json);
    } catch (e) {
      AppLogger.warning('[LocalAI] Failed to cache catalog', error: e);
    }
  }

  // ---------------------------------------------------------------------------
  // Installed models (persisted in SharedPreferences)
  // ---------------------------------------------------------------------------

  /// Returns the list of locally installed models.
  List<InstalledLocalModel> getInstalledModels() => getManagedModels()
      .where((m) => m.purpose == LocalModelPurpose.chat)
      .toList();

  /// Every downloaded artifact, including speech and subtitle translation.
  List<InstalledLocalModel> getManagedModels() {
    final json = _prefs.getString(_installedModelsKey);
    if (json == null) return [];
    try {
      final list = jsonDecode(json) as List<dynamic>;
      return list
          .map(
            (e) => _normalizeInstalledModelPath(
              InstalledLocalModel.fromJson(e as Map<String, dynamic>),
            ),
          )
          .toList();
    } catch (e) {
      AppLogger.warning('[LocalAI] Failed to parse installed models', error: e);
      return [];
    }
  }

  InstalledLocalModel _normalizeInstalledModelPath(InstalledLocalModel model) {
    final normalizedPath = _normalizeLocalPath(model.localPath);
    if (normalizedPath == model.localPath) return model;

    return InstalledLocalModel(
      catalogId: model.catalogId,
      displayName: model.displayName,
      localPath: normalizedPath,
      sizeBytes: model.sizeBytes,
      installedAt: model.installedAt,
      runtimeArtifactId: model.runtimeArtifactId,
      purpose: model.purpose,
    );
  }

  String _normalizeLocalPath(String path) {
    // Normalize based on the path's own shape rather than the host OS so
    // legacy metadata written on a different platform (and tests running on a
    // non-Windows CI) resolve deterministically. A drive-letter prefix or any
    // backslash marks a Windows path.
    final looksWindows =
        RegExp(r'^[A-Za-z]:').hasMatch(path) || path.contains(r'\');
    if (Platform.isWindows || looksWindows) {
      return path.replaceAll('/', r'\');
    }
    return path.replaceAll(r'\', '/');
  }

  /// Returns the currently selected (active) model, or null.
  InstalledLocalModel? getSelectedModel() {
    final id = _prefs.getString(_selectedModelIdKey);
    if (id == null) return null;
    return getManagedModels().cast<InstalledLocalModel?>().firstWhere(
      (m) => m?.catalogId == id,
      orElse: () => null,
    );
  }

  /// Whether CB Agent has already shown its local-model setup guide.
  bool get chatGuideShown => _prefs.getBool(_chatGuideShownKey) ?? false;

  Future<void> markChatGuideShown() => _prefs.setBool(_chatGuideShownKey, true);

  /// Marks a model as the active model for inference.
  Future<void> setSelectedModel(String catalogId) async {
    if (!getInstalledModels().any((m) => m.catalogId == catalogId)) {
      throw StateError("This model cannot be used by CB Agent.");
    }
    await _prefs.setString(_selectedModelIdKey, catalogId);
    final model = getSelectedModel();
    if (model != null) {
      // Settings and the chat picker must restore the same explicit choice.
      await _prefs.setString('ai_chat_last_provider_id', '__local_ai__');
      await _prefs.setString('ai_chat_last_model_name', model.displayName);
    }
    AppLogger.info('[LocalAI] Selected model: $catalogId');
  }

  /// The folder the user picked for new model downloads, or null when the
  /// default location is used.
  String? getCustomModelStorageDirectory() {
    final stored = _prefs.getString(_modelStorageDirKey);
    if (stored == null || stored.trim().isEmpty) return null;
    return _normalizeLocalPath(stored);
  }

  /// Folder that new downloads are saved into: the user's choice, otherwise
  /// `<Documents>/local_ai_models`. Installed models keep their own path.
  Future<String> getModelStorageDirectory() async {
    final custom = getCustomModelStorageDirectory();
    if (custom != null) return custom;
    final dir = await _documentsDirectoryProvider();
    return _normalizeLocalPath(
      '${dir.path}${Platform.pathSeparator}local_ai_models',
    );
  }

  /// Sets the folder for new model downloads; null restores the default.
  ///
  /// Throws a [FileSystemException] when the folder cannot be written, so a
  /// read-only or sandboxed pick fails here instead of mid-download.
  Future<void> setModelStorageDirectory(String? path) async {
    if (path == null || path.trim().isEmpty) {
      await _prefs.remove(_modelStorageDirKey);
      AppLogger.info('[LocalAI] Model storage reset to default');
      return;
    }

    final normalized = _normalizeLocalPath(path.trim());
    final dir = Directory(normalized);
    await dir.create(recursive: true);
    final probe = File(
      '${dir.path}${Platform.pathSeparator}.cb_write_test_${DateTime.now().microsecondsSinceEpoch}',
    );
    await probe.writeAsString('');
    await probe.delete();

    await _prefs.setString(_modelStorageDirKey, normalized);
    AppLogger.info('[LocalAI] Model storage set to $normalized');
  }

  /// Installed models whose file exists but lies outside the current storage
  /// folder, i.e. the ones [moveInstalledModelsToStorage] would move.
  Future<List<InstalledLocalModel>> modelsOutsideStorage() async {
    final storageDir = await getModelStorageDirectory();
    final result = <InstalledLocalModel>[];
    for (final model in getManagedModels()) {
      if (_samePath(model.localPath, _storagePathFor(storageDir, model))) {
        continue;
      }
      if (await File(model.localPath).exists()) result.add(model);
    }
    return result;
  }

  /// Moves every installed model into the current storage folder and updates
  /// its metadata as soon as it lands, so a failure part-way leaves each model
  /// usable at exactly one recorded path.
  ///
  /// A same-volume move is a rename; across volumes the file is copied with
  /// progress and the original deleted afterwards.
  Future<void> moveInstalledModelsToStorage({
    required void Function(ModelMoveProgress) onProgress,
  }) async {
    final storageDir = await getModelStorageDirectory();
    final pending = await modelsOutsideStorage();
    final sizes = <String, int>{
      for (final model in pending)
        model.catalogId:
            await File(model.localPath).length() +
            (SubtitleModelCatalog.projectors[model.catalogId]?.size ?? 0),
    };
    final totalBytes = sizes.values.fold<int>(0, (sum, size) => sum + size);
    var movedBytes = 0;

    void report(int movedModels, String? currentName, int bytes) {
      onProgress(
        ModelMoveProgress(
          currentModelName: currentName,
          movedModels: movedModels,
          totalModels: pending.length,
          movedBytes: bytes,
          totalBytes: totalBytes,
        ),
      );
    }

    if (pending.isEmpty) {
      report(0, null, 0);
      return;
    }

    for (final model in pending) {
      await _releaseModelUsers(model.catalogId);
    }

    // llama-server keeps the GGUF open, which blocks rename/delete on Windows.
    if (pending.any((m) => m.purpose == LocalModelPurpose.chat)) {
      for (final runtime in [_ggufChatRuntime, _chatRuntime]) {
        if (runtime is LocalAiModelFileHolder) {
          await (runtime as LocalAiModelFileHolder).releaseModelFiles();
        }
      }
    }

    for (var i = 0; i < pending.length; i++) {
      final model = pending[i];
      final destination = _storagePathFor(storageDir, model);
      final baseBytes = movedBytes;
      report(i, model.displayName, baseBytes);

      AppLogger.info('[LocalAI] Moving ${model.catalogId} to $destination');
      final encoder = SubtitleModelCatalog.projectors[model.catalogId];
      final oldEncoder = encoder == null
          ? null
          : File.fromUri(File(model.localPath).uri.resolve(encoder.name));
      final newEncoder = encoder == null
          ? null
          : File.fromUri(File(destination).uri.resolve(encoder.name));
      if (oldEncoder != null && newEncoder != null) {
        await _moveModelFile(
          oldEncoder.path,
          newEncoder.path,
          onBytes: (bytes) => report(i, model.displayName, baseBytes + bytes),
        );
      }
      try {
        await _moveModelFile(
          model.localPath,
          destination,
          onBytes: (bytes) => report(
            i,
            model.displayName,
            baseBytes + (encoder?.size ?? 0) + bytes,
          ),
        );
      } catch (_) {
        if (oldEncoder != null &&
            newEncoder != null &&
            !await oldEncoder.exists()) {
          await _moveModelFile(
            newEncoder.path,
            oldEncoder.path,
            onBytes: (_) {},
          );
        }
        rethrow;
      }
      movedBytes += sizes[model.catalogId]!;

      final models = getManagedModels();
      final index = models.indexWhere((m) => m.catalogId == model.catalogId);
      if (index >= 0) {
        models[index] = InstalledLocalModel(
          catalogId: model.catalogId,
          displayName: model.displayName,
          localPath: destination,
          sizeBytes: model.sizeBytes,
          installedAt: model.installedAt,
          runtimeArtifactId: model.runtimeArtifactId,
          purpose: model.purpose,
        );
        await _saveInstalledModels(models, changedIds: {model.catalogId});
      }
      await _deleteIfEmpty(File(model.localPath).parent);
    }

    report(pending.length, null, movedBytes);
    AppLogger.info('[LocalAI] Moved ${pending.length} model(s) to $storageDir');
  }

  String _storagePathFor(String storageDir, InstalledLocalModel model) {
    final fileName = model.localPath.split(RegExp(r'[\\/]')).last;
    return _normalizeLocalPath(
      '$storageDir${Platform.pathSeparator}'
      '${model.catalogId.replaceAll('/', '_')}'
      '${Platform.pathSeparator}$fileName',
    );
  }

  bool _samePath(String a, String b) {
    final left = _normalizeLocalPath(a);
    final right = _normalizeLocalPath(b);
    return Platform.isWindows
        ? left.toLowerCase() == right.toLowerCase()
        : left == right;
  }

  Future<void> _moveModelFile(
    String sourcePath,
    String destinationPath, {
    required void Function(int bytes) onBytes,
  }) async {
    final source = File(sourcePath);
    final destination = File(destinationPath);
    await destination.parent.create(recursive: true);
    if (await destination.exists()) {
      await destination.delete();
    }

    try {
      await source.rename(destinationPath);
      onBytes(await destination.length());
      return;
    } on FileSystemException {
      // Different volume (or a transient lock): fall back to copy + delete.
    }

    final temp = File('$destinationPath.part');
    final sink = temp.openWrite();
    var copied = 0;
    var lastReported = 0;
    try {
      await for (final chunk in source.openRead()) {
        sink.add(chunk);
        copied += chunk.length;
        // Per-chunk callbacks would rebuild the dialog thousands of times.
        if (copied - lastReported >= 8 * 1024 * 1024) {
          lastReported = copied;
          onBytes(copied);
        }
      }
      await sink.flush();
      await sink.close();
    } catch (_) {
      await sink.close();
      if (await temp.exists()) await temp.delete();
      rethrow;
    }
    await temp.rename(destinationPath);
    onBytes(copied);

    try {
      await source.delete();
    } catch (e) {
      // The copy is complete and becomes the recorded path; a leftover
      // original only costs disk space.
      AppLogger.warning(
        '[LocalAI] Moved model but could not delete $sourcePath',
        error: e,
      );
    }
  }

  Future<void> _deleteIfEmpty(Directory dir) async {
    try {
      if (await dir.exists() && await dir.list().isEmpty) {
        await dir.delete();
      }
    } catch (_) {
      // Best effort: an empty leftover folder is harmless.
    }
  }

  /// Downloads and installs a model artifact from Hugging Face.
  ///
  /// HF token is only required for private/gated models.
  ///
  /// When [isCancelled] turns true the partial download is deleted and
  /// [LocalModelDownloadCancelled] is thrown.
  Future<InstalledLocalModel> installModel(
    HuggingFaceModelEntry entry, {
    required void Function(ModelDownloadProgress) onProgress,
    bool Function()? isCancelled,
    Future<void>? cancelSignal,
  }) async {
    final storage = await getModelStorageDirectory();
    // Keep lock files outside model folders so moves/uninstalls can remove
    // empty artifact directories without deleting a lock another window uses.
    final directory = Directory(
      '$storage${Platform.pathSeparator}.download-locks',
    );
    await directory.create(recursive: true);
    final lock = await File(
      '${directory.path}${Platform.pathSeparator}${entry.id.replaceAll('/', '_')}.lock',
    ).open(mode: FileMode.append);
    var locked = false;
    try {
      // Non-blocking OS lock: another video window may already be downloading.
      try {
        await lock.lock(FileLock.exclusive);
        locked = true;
      } on FileSystemException {
        throw StateError('This model is being downloaded in another window.');
      }
      await refreshInstalledModels();
      return await _installModel(
        entry,
        onProgress: onProgress,
        isCancelled: isCancelled,
        cancelSignal: cancelSignal,
      );
    } finally {
      if (locked) await lock.unlock();
      await lock.close();
    }
  }

  Future<InstalledLocalModel> _installModel(
    HuggingFaceModelEntry entry, {
    required void Function(ModelDownloadProgress) onProgress,
    bool Function()? isCancelled,
    Future<void>? cancelSignal,
  }) async {
    AppLogger.info('[LocalAI] Installing model: ${entry.id}');

    if (getManagedModels().any((m) => m.catalogId == entry.id)) {
      throw StateError("Model already installed.");
    }
    if (isCancelled?.call() ?? false) throw const LocalModelDownloadCancelled();
    final storageDir = await getModelStorageDirectory();
    final modelDir = Directory(
      _normalizeLocalPath(
        '$storageDir${Platform.pathSeparator}${entry.id.replaceAll('/', '_')}',
      ),
    );
    await modelDir.create(recursive: true);

    final modelPath = _normalizeLocalPath(
      '${modelDir.path}${Platform.pathSeparator}${entry.artifactFileName}',
    );
    final encoder = SubtitleModelCatalog.projectors[entry.id];
    var runtimeSize = 0;
    var totalBytes = entry.sizeBytes ?? 0;
    var installedSize = 0;
    void progress(int bytes, int total) {
      onProgress(
        ModelDownloadProgress(
          catalogId: entry.id,
          downloadedBytes: bytes,
          totalBytes: total,
          state: LocalModelDownloadState.downloading,
        ),
      );
    }

    final verified = <File, File>{};
    try {
      if (encoder != null) {
        progress(0, totalBytes);
        await SpeechRuntime.ensure(
          client: _httpClient,
          cancelSignal: cancelSignal,
          progress: (n) {
            runtimeSize = SpeechRuntime.downloadBytes;
            totalBytes = entry.sizeBytes! + runtimeSize;
            progress(n, totalBytes);
          },
        );
      }
      final token = await getHuggingFaceToken();
      final artifacts = [
        (
          name: entry.artifactFileName,
          size: entry.sizeBytes == null
              ? null
              : entry.sizeBytes! - (encoder?.size ?? 0),
          sha256: entry.sha256,
        ),
        ?encoder,
      ];
      for (final part in artifacts) {
        if (isCancelled?.call() ?? false) {
          throw const LocalModelDownloadCancelled();
        }
        final file = part.name == entry.artifactFileName
            ? File(modelPath)
            : File.fromUri(File(modelPath).uri.resolve(part.name));
        final temp = File('${file.path}.part');
        verified[temp] = file;
        installedSize += await _downloadPart(
          _artifactUri(entry, part.name),
          temp,
          part.size,
          part.sha256,
          token,
          cancelSignal,
          isCancelled,
          (count, length) => progress(
            runtimeSize + installedSize + count,
            totalBytes > 0 ? totalBytes : length,
          ),
        );
      }
      if (isCancelled?.call() ?? false) {
        throw const LocalModelDownloadCancelled();
      }
      // Publish the decoder last. No partial pair is registered as installed.
      File? publishedEncoder;
      try {
        for (final pair in verified.entries.toList().reversed) {
          final published = await pair.key.rename(pair.value.path);
          if (published.path != modelPath) publishedEncoder = published;
        }
      } on FileSystemException {
        await publishedEncoder?.delete();
        rethrow;
      }
    } on http.RequestAbortedException {
      throw const LocalModelDownloadCancelled();
    } finally {
      for (final temp in verified.keys) {
        if (await temp.exists()) await temp.delete();
      }
    }

    final installed = InstalledLocalModel(
      catalogId: entry.id,
      displayName: entry.displayName,
      localPath: modelPath,
      sizeBytes: installedSize,
      installedAt: DateTime.now(),
      runtimeArtifactId: entry.artifactFileName,
      purpose: entry.purpose,
    );

    final current = getManagedModels();
    current.add(installed);
    await _saveInstalledModels(current, changedIds: {installed.catalogId});

    // Auto-select if this is the first model
    if (entry.purpose == LocalModelPurpose.chat && getSelectedModel() == null) {
      await setSelectedModel(entry.id);
    }

    onProgress(
      ModelDownloadProgress(
        catalogId: entry.id,
        downloadedBytes: installedSize + runtimeSize,
        totalBytes: totalBytes > 0 ? totalBytes : installedSize,
        state: LocalModelDownloadState.completed,
      ),
    );

    AppLogger.info('[LocalAI] Model installed: ${entry.id}');
    return installed;
  }

  Future<int> _downloadPart(
    Uri uri,
    File temp,
    int? expectedSize,
    String? expectedHash,
    String? token,
    Future<void>? cancelSignal,
    bool Function()? isCancelled,
    void Function(int, int) progress,
  ) async {
    final request = http.AbortableRequest(
      'GET',
      uri,
      abortTrigger: cancelSignal,
    )..headers['Accept'] = 'application/octet-stream';
    if (token != null && token.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $token';
    }
    final response = await _httpClient.send(request);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      await response.stream.drain<void>();
      throw HttpException(
        'Hugging Face download failed (${response.statusCode}) for $uri',
        uri: uri,
      );
    }
    final length = response.contentLength ?? expectedSize ?? 0;
    var received = 0;
    progress(0, length);
    // Bound buffered writes for multi-GB encoders. On cancellation, leave
    // the response stream before closing and deleting the partial file.
    final sink = temp.openWrite();
    var buffered = 0;
    try {
      await for (final chunk in response.stream) {
        if (isCancelled?.call() ?? false) {
          throw const LocalModelDownloadCancelled();
        }
        received += chunk.length;
        if (expectedSize != null && received > expectedSize) {
          throw const FormatException('Model download exceeds expected size.');
        }
        sink.add(chunk);
        buffered += chunk.length;
        if (buffered >= 1024 * 1024) {
          await sink.flush();
          buffered = 0;
        }
        progress(received, length);
      }
    } finally {
      await sink.close();
    }
    if (isCancelled?.call() ?? false) throw const LocalModelDownloadCancelled();
    if (length > 0 && received != length ||
        expectedSize != null && received != expectedSize) {
      throw const FormatException(
        'Incomplete model download. Retry the download.',
      );
    }
    if (expectedHash != null &&
        (await sha256OfFile(temp.path)).toString() != expectedHash) {
      throw const FormatException(
        'Model checksum mismatch. Retry the download.',
      );
    }
    return received;
  }

  Uri _artifactUri(HuggingFaceModelEntry entry, String name) {
    return Uri.https(
      'huggingface.co',
      '/${entry.repositoryId ?? entry.id}/resolve/${entry.revision}/$name',
      const {'download': 'true'},
    );
  }

  /// Uninstalls a model (removes local files and metadata).
  Future<void> uninstallModel(String catalogId) async {
    final models = getManagedModels();
    final target = models.cast<InstalledLocalModel?>().firstWhere(
      (m) => m?.catalogId == catalogId,
      orElse: () => null,
    );

    if (target == null) {
      AppLogger.warning('[LocalAI] Model not found for uninstall: $catalogId');
      return;
    }

    await _releaseModelUsers(catalogId);
    if (target.purpose == LocalModelPurpose.chat) {
      for (final runtime in [_ggufChatRuntime, _chatRuntime]) {
        if (runtime is LocalAiModelFileHolder) {
          await (runtime as LocalAiModelFileHolder).releaseModelFiles();
        }
      }
    }
    // Keep the metadata if deletion fails so the user can retry.
    final file = File(target.localPath);
    final encoder = SubtitleModelCatalog.projectors[catalogId];
    if (encoder != null) {
      final sidecar = File.fromUri(file.uri.resolve(encoder.name));
      if (await sidecar.exists()) await sidecar.delete();
    }
    if (await file.exists()) await file.delete();
    final wasSelected = _prefs.getString(_selectedModelIdKey) == catalogId;
    models.removeWhere((m) => m.catalogId == catalogId);
    await _saveInstalledModels(models, changedIds: {catalogId});
    if (wasSelected) await _prefs.remove(_selectedModelIdKey);

    AppLogger.info('[LocalAI] Model uninstalled: $catalogId');
  }

  static Future<void> _registryTail = Future<void>.value();

  Future<void> _saveInstalledModels(
    List<InstalledLocalModel> models, {
    required Set<String> changedIds,
  }) async {
    final previous = _registryTail;
    final done = Completer<void>();
    _registryTail = done.future;
    await previous;
    RandomAccessFile? lock;
    var locked = false;
    try {
      // A stable lock outside the configurable storage folder protects the
      // shared registry across app/video processes and concurrent downloads.
      final documents = await _documentsDirectoryProvider();
      final directory = Directory(
        '${documents.path}${Platform.pathSeparator}local_ai_models',
      );
      await directory.create(recursive: true);
      lock = await File(
        '${directory.path}${Platform.pathSeparator}.registry.lock',
      ).open(mode: FileMode.append);
      await lock.lock(FileLock.blockingExclusive);
      locked = true;
      await _prefs.reload();
      final merged = getManagedModels()
        ..removeWhere((m) => changedIds.contains(m.catalogId));
      merged.addAll(models.where((m) => changedIds.contains(m.catalogId)));
      final json = jsonEncode(merged.map((m) => m.toJson()).toList());
      await _prefs.setString(_installedModelsKey, json);
      _installedSnapshot = json;
      if (!_installedModelsController.isClosed) {
        _installedModelsController.add(null);
      }
    } catch (e) {
      AppLogger.error('[LocalAI] Failed to save installed models', error: e);
      rethrow;
    } finally {
      try {
        if (locked) await lock!.unlock();
      } finally {
        try {
          await lock?.close();
        } finally {
          done.complete();
        }
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Advisory inference (runtime adapter boundary)
  // ---------------------------------------------------------------------------

  /// Requests cleanup suggestions for the given junk items.
  ///
  /// Returns a list of advisory suggestions. Each suggestion is validated
  /// against the Disk Cleaner safety rules before it can affect the UI.
  ///
  /// If no model is installed or the runtime is unavailable, returns an empty list.
  Future<List<AdvisorSuggestion>> requestAdvisory(List<JunkItem> items) async {
    final model = getSelectedModel();
    if (model == null) {
      AppLogger.debug('[LocalAI] No model selected; skipping advisory');
      return [];
    }

    AppLogger.info(
      '[LocalAI] Requesting advisory for ${items.length} item(s) with model ${model.catalogId}',
    );

    // Stub: In a real implementation, serialize items to JSON, invoke the
    // runtime adapter (for example a LiteRT-LM binding), parse structured output,
    // and validate every suggested path against CleanerPathSafety.
    //
    // For now, return an empty list (no-op advisory).
    return [];
  }

  /// Sends a chat message to the selected local model.
  Future<String> sendChatMessage({
    required String message,
    String? systemPrompt,
  }) async {
    final buffer = StringBuffer();
    await for (final chunk in sendChatMessageStream(
      message: message,
      systemPrompt: systemPrompt,
    )) {
      buffer.write(chunk);
    }
    return buffer.toString().trim();
  }

  /// Streams a chat response from the selected local model.
  Stream<String> sendChatMessageStream({
    required String message,
    String? systemPrompt,
    List<Map<String, String>>? messages,
    bool directResponse = false,
  }) async* {
    final model = getSelectedModel();
    if (model == null) {
      throw StateError('No local AI model is selected.');
    }

    final runtime = model.runtimeKind == LocalModelRuntimeKind.llamaCpp
        ? _ggufChatRuntime
        : _chatRuntime;

    if (directResponse &&
        messages != null &&
        runtime is LocalAiDirectConversationRuntime) {
      yield* (runtime as LocalAiDirectConversationRuntime)
          .sendDirectConversationStream(
            model: model,
            messages: messages,
            systemPrompt: systemPrompt,
            maxTokens: getMaxContextTokens(),
          );
      return;
    }
    if (messages != null && runtime is LocalAiConversationRuntime) {
      yield* (runtime as LocalAiConversationRuntime).sendConversationStream(
        model: model,
        messages: messages,
        systemPrompt: systemPrompt,
        maxTokens: getMaxContextTokens(),
      );
      return;
    }

    yield* runtime.sendMessageStream(
      model: model,
      message: message,
      systemPrompt: systemPrompt,
      maxTokens: getMaxContextTokens(),
    );
  }

  /// Returns the configured context window (in tokens), clamped to the
  /// supported range. Falls back to [defaultContextTokens] when unset.
  int getMaxContextTokens() {
    final stored = _prefs.getInt(_maxTokensKey) ?? defaultContextTokens;
    return stored.clamp(minContextTokens, maxContextTokens);
  }

  /// Persists the desired context window (in tokens), clamped to range.
  Future<void> setMaxContextTokens(int tokens) async {
    final clamped = tokens.clamp(minContextTokens, maxContextTokens);
    await _prefs.setInt(_maxTokensKey, clamped);
    AppLogger.info('[LocalAI] Context window set to $clamped tokens');
  }

  /// Releases both chat runtimes. Must be called on app shutdown so any
  /// spawned llama-server.exe child process is terminated instead of leaking.
  Future<void> dispose() async {
    for (final id in _modelUsers.keys.toList()) {
      await _releaseModelUsers(id);
    }
    _modelUsers.clear();
    await _installedModelsController.close();
    await _ggufChatRuntime.dispose();
    await _chatRuntime.dispose();
  }
}

/// Thrown by [LocalAiAdvisorService.installModel] when its download is
/// cancelled.
class LocalModelDownloadCancelled implements Exception {
  const LocalModelDownloadCancelled();

  @override
  String toString() => 'Model download cancelled.';
}
