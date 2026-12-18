import 'dart:convert';
import 'dart:io';

import 'package:cb_file_manager/models/local_ai/local_ai_advisor_model.dart';
import 'package:cb_file_manager/services/local_ai/local_ai_advisor_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('LocalAiAdvisorService', () {
    late LocalAiAdvisorService service;
    late SharedPreferences prefs;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      service = LocalAiAdvisorService(
        secureStorage: const FlutterSecureStorage(),
        prefs: prefs,
      );
    });

    test(
      '14.01 offers small agent models and preserves existing selections',
      () async {
        const selectedId = 'ggml-org/Qwen3-1.7B-GGUF';
        await prefs.setString('local_ai_selected_model_id', selectedId);
        // An old cached entry must not override the current curated recommendation.
        await prefs.setString(
          'local_ai_catalog_cache',
          jsonEncode([
            const HuggingFaceModelEntry(
              id: 'unsloth/Qwen3.5-2B-GGUF',
              displayName: 'Stale name',
              artifactFileName: 'old.gguf',
            ).toJson(),
          ]),
        );
        final catalog = await service.fetchModelCatalog();
        expect(catalog.first.id, 'unsloth/Qwen3.5-4B-GGUF');
        expect(catalog.first.artifactFileName, 'Qwen3.5-4B-Q4_K_M.gguf');
        expect(
          catalog.map((entry) => entry.id).toSet(),
          hasLength(catalog.length),
        );
        expect(catalog, hasLength(10));
        expect(catalog.every((entry) => entry.compatible), isTrue);
        expect(
          catalog.take(3).every((entry) => entry.sizeBytes! < 2800000000),
          isTrue,
        );
        expect(catalog.any((entry) => entry.id == selectedId), isTrue);
        expect(
          catalog.any((entry) => entry.id == 'unsloth/Qwen3-0.6B-GGUF'),
          isTrue,
        );
        expect(prefs.getString('local_ai_selected_model_id'), selectedId);
        expect(
          service.pinnedModel.artifactFileName.endsWith(
            Platform.isWindows ? '.gguf' : '.litertlm',
          ),
          isTrue,
        );
        for (final entry in catalog) {
          expect(
            service.catalogEntryFor(entry.id)?.artifactFileName,
            entry.artifactFileName,
          );
        }
      },
    );

    test('14.02 returns empty installed models list initially', () {
      final installed = service.getInstalledModels();
      expect(installed, isEmpty);
    });

    test('14.03 selected model is null when none installed', () {
      final selected = service.getSelectedModel();
      expect(selected, isNull);
    });

    test('14.04 returns empty advisory when no model selected', () async {
      final suggestions = await service.requestAdvisory([]);
      expect(suggestions, isEmpty);
    });

    test('14.05 persists and retrieves installed model metadata', () async {
      final model = InstalledLocalModel(
        catalogId: 'test/model',
        displayName: 'Test Model',
        localPath: '/fake/path/model.bin',
        sizeBytes: 1000000,
        installedAt: DateTime.now(),
        runtimeArtifactId: 'test_artifact',
      );

      // Manually persist via prefs for testing
      await prefs.setString(
        'local_ai_installed_models',
        '[${_modelToJsonString(model)}]',
      );

      final installed = service.getInstalledModels();
      expect(installed, hasLength(1));
      expect(installed.first.catalogId, model.catalogId);
      expect(installed.first.displayName, model.displayName);
    });

    test('14.06 selects and retrieves active model', () async {
      final model = InstalledLocalModel(
        catalogId: 'test/model-active',
        displayName: 'Active Model',
        localPath: '/fake/path/active.bin',
        sizeBytes: 2000000,
        installedAt: DateTime.now(),
      );

      await prefs.setString(
        'local_ai_installed_models',
        '[${_modelToJsonString(model)}]',
      );

      await service.setSelectedModel(model.catalogId);

      final selected = service.getSelectedModel();
      expect(selected, isNotNull);
      expect(selected!.catalogId, model.catalogId);
    });

    test('14.07 normalizes legacy mixed separators on Windows', () async {
      final model = InstalledLocalModel(
        catalogId: 'test/model-legacy-path',
        displayName: 'Legacy Path Model',
        localPath: r'C:\Users\tester\Documents/local_ai_models/model.bin',
        sizeBytes: 3000000,
        installedAt: DateTime.now(),
      );

      await prefs.setString(
        'local_ai_installed_models',
        '[${_modelToJsonString(model)}]',
      );

      final installed = service.getInstalledModels();
      expect(installed, hasLength(1));
      expect(installed.first.localPath, isNot(contains('/')));
      expect(installed.first.localPath, contains(r'\local_ai_models\'));
    });

    test(
      '14.08 downloads model artifact and persists real file metadata',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('local_ai_test_');
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final chunks = <List<int>>[
          utf8.encode('abc'),
          utf8.encode('defg'),
          utf8.encode('hi'),
        ];
        final client = _FakeDownloadClient(chunks: chunks);
        service = LocalAiAdvisorService(
          secureStorage: const FlutterSecureStorage(),
          prefs: prefs,
          httpClient: client,
          documentsDirectoryProvider: () async => tempDir,
        );

        const entry = HuggingFaceModelEntry(
          id: 'test/model-download',
          displayName: 'Download Model',
          artifactFileName: 'model.safetensors',
        );
        final progressUpdates = <ModelDownloadProgress>[];

        final installed = await service.installModel(
          entry,
          onProgress: progressUpdates.add,
        );

        final installedFile = File(installed.localPath);
        expect(await installedFile.exists(), isTrue);
        expect(await installedFile.readAsString(), 'abcdefghi');
        expect(installed.sizeBytes, 9);
        expect(installed.runtimeArtifactId, 'model.safetensors');
        expect(progressUpdates, isNotEmpty);
        expect(progressUpdates.last.state, LocalModelDownloadState.completed);
        expect(progressUpdates.last.downloadedBytes, 9);

        final models = service.getInstalledModels();
        expect(models, hasLength(1));
        expect(models.first.localPath, installed.localPath);
      },
    );

    test(
      '14.08b saves downloads to the chosen folder and moves installed models',
      () async {
        final docsDir = await Directory.systemTemp.createTemp('local_ai_docs_');
        final customDir = await Directory.systemTemp.createTemp(
          'local_ai_custom_',
        );
        final releasingRuntime = _ReleasingChatRuntime();
        addTearDown(() async {
          for (final dir in [docsDir, customDir]) {
            if (await dir.exists()) await dir.delete(recursive: true);
          }
        });

        service = LocalAiAdvisorService(
          secureStorage: const FlutterSecureStorage(),
          prefs: prefs,
          httpClient: _FakeDownloadClient(chunks: [utf8.encode('abc')]),
          documentsDirectoryProvider: () async => docsDir,
          ggufChatRuntime: releasingRuntime,
        );

        expect(service.getCustomModelStorageDirectory(), isNull);
        expect(
          await service.getModelStorageDirectory(),
          endsWith('local_ai_models'),
        );

        final target = '${customDir.path}${Platform.pathSeparator}models';
        await service.setModelStorageDirectory(target);
        expect(service.getCustomModelStorageDirectory(), isNotNull);
        expect(await Directory(target).exists(), isTrue);
        // The write probe must not be left behind.
        expect(await Directory(target).list().isEmpty, isTrue);

        final installed = await service.installModel(
          const HuggingFaceModelEntry(
            id: 'test/custom-location',
            displayName: 'Custom Location',
            artifactFileName: 'model.gguf',
          ),
          onProgress: (_) {},
        );
        expect(
          File(installed.localPath).parent.parent.path,
          await service.getModelStorageDirectory(),
        );
        expect(await File(installed.localPath).readAsString(), 'abc');

        await service.setModelStorageDirectory(null);
        expect(service.getCustomModelStorageDirectory(), isNull);
        expect(
          await service.getModelStorageDirectory(),
          startsWith(docsDir.path),
        );
        // Changing the folder alone does not touch installed models.
        expect(
          service.getInstalledModels().single.localPath,
          installed.localPath,
        );
        expect(await service.modelsOutsideStorage(), hasLength(1));

        final updates = <ModelMoveProgress>[];
        await service.moveInstalledModelsToStorage(onProgress: updates.add);

        final moved = service.getInstalledModels().single;
        expect(moved.localPath, startsWith(docsDir.path));
        expect(moved.localPath, endsWith('model.gguf'));
        expect(await File(moved.localPath).readAsString(), 'abc');
        expect(await File(installed.localPath).exists(), isFalse);
        // The emptied per-model folder is cleaned up.
        expect(await File(installed.localPath).parent.exists(), isFalse);
        expect(updates.last.isComplete, isTrue);
        expect(updates.last.movedBytes, 3);
        expect(updates.last.totalBytes, 3);
        expect(await service.modelsOutsideStorage(), isEmpty);
        expect(releasingRuntime.releaseCount, 1);
      },
    );

    test(
      '14.09 flags .safetensors artifacts as not runnable, allows .litertlm and .gguf',
      () {
        final safetensors = InstalledLocalModel(
          catalogId: 'legacy/model',
          displayName: 'Legacy',
          localPath: r'C:\models\model.safetensors',
          sizeBytes: 10,
          installedAt: DateTime.now(),
        );
        final litertlm = InstalledLocalModel(
          catalogId: 'litert/model',
          displayName: 'LiteRT',
          localPath: r'C:\models\functiongemma-270m.litertlm',
          sizeBytes: 10,
          installedAt: DateTime.now(),
        );
        final gguf = InstalledLocalModel(
          catalogId: 'qwen/model',
          displayName: 'Qwen GGUF',
          localPath: r'C:\models\Qwen3-0.6B-Q4_K_M.gguf',
          sizeBytes: 10,
          installedAt: DateTime.now(),
        );

        expect(safetensors.isRunnableArtifact, isFalse);
        expect(litertlm.isRunnableArtifact, isTrue);
        expect(gguf.isRunnableArtifact, isTrue);
        expect(safetensors.runtimeKind, LocalModelRuntimeKind.unsupported);
        expect(litertlm.runtimeKind, LocalModelRuntimeKind.liteRtLm);
        expect(gguf.runtimeKind, LocalModelRuntimeKind.llamaCpp);
      },
    );

    test(
      '14.10 context window defaults and clamps to supported range',
      () async {
        expect(
          service.getMaxContextTokens(),
          LocalAiAdvisorService.defaultContextTokens,
        );

        await service.setMaxContextTokens(8192);
        expect(service.getMaxContextTokens(), 8192);

        await service.setMaxContextTokens(999999);
        expect(
          service.getMaxContextTokens(),
          LocalAiAdvisorService.maxContextTokens,
        );

        await service.setMaxContextTokens(1);
        expect(
          service.getMaxContextTokens(),
          LocalAiAdvisorService.minContextTokens,
        );
      },
    );

    test('14.11 streams local chat chunks from runtime', () async {
      final model = InstalledLocalModel(
        catalogId: 'litert/model-stream',
        displayName: 'LiteRT Stream',
        localPath: r'C:\models\functiongemma-270m.litertlm',
        sizeBytes: 10,
        installedAt: DateTime.now(),
      );
      await prefs.setString(
        'local_ai_installed_models',
        '[${_modelToJsonString(model)}]',
      );
      await prefs.setString('local_ai_selected_model_id', model.catalogId);

      service = LocalAiAdvisorService(
        secureStorage: const FlutterSecureStorage(),
        prefs: prefs,
        chatRuntime: const _FakeChatRuntime(['Hello', ' ', 'there']),
      );

      final chunks = await service
          .sendChatMessageStream(message: 'Hi', systemPrompt: 'System')
          .toList();

      expect(chunks, ['Hello', ' ', 'there']);
      expect(await service.sendChatMessage(message: 'Hi'), 'Hello there');
    });

    test('14.12 dispatches GGUF models to ggufChatRuntime', () async {
      final ggufModel = InstalledLocalModel(
        catalogId: 'qwen/gguf',
        displayName: 'Qwen GGUF',
        localPath: r'C:\models\Qwen3-0.6B-Q4_K_M.gguf',
        sizeBytes: 10,
        installedAt: DateTime.now(),
      );
      await prefs.setString(
        'local_ai_installed_models',
        '[${_modelToJsonString(ggufModel)}]',
      );
      await prefs.setString('local_ai_selected_model_id', ggufModel.catalogId);

      service = LocalAiAdvisorService(
        secureStorage: const FlutterSecureStorage(),
        prefs: prefs,
        chatRuntime: const _FakeChatRuntime(['LiteRT', 'response']),
        ggufChatRuntime: const _FakeChatRuntime(['GGUF', 'response']),
      );

      final chunks = await service
          .sendChatMessageStream(message: 'Hi', systemPrompt: 'System')
          .toList();

      // Should use GGUF runtime for .gguf artifacts
      expect(chunks, ['GGUF', 'response']);
    });
  });
}

String _modelToJsonString(InstalledLocalModel model) {
  return jsonEncode(model.toJson());
}

class _FakeDownloadClient extends http.BaseClient {
  final List<List<int>> chunks;

  _FakeDownloadClient({required this.chunks});

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final totalBytes = chunks.fold<int>(0, (sum, chunk) => sum + chunk.length);
    return http.StreamedResponse(
      Stream<List<int>>.fromIterable(chunks),
      200,
      contentLength: totalBytes,
      request: request,
    );
  }
}

class _FakeChatRuntime implements LocalAiChatRuntime {
  final List<String> chunks;

  const _FakeChatRuntime(this.chunks);

  @override
  Future<String> sendMessage({
    required InstalledLocalModel model,
    required String message,
    String? systemPrompt,
    int maxTokens = 4096,
  }) async {
    return chunks.join();
  }

  @override
  Stream<String> sendMessageStream({
    required InstalledLocalModel model,
    required String message,
    String? systemPrompt,
    int maxTokens = 4096,
  }) {
    return Stream<String>.fromIterable(chunks);
  }

  @override
  Future<void> dispose() async {}
}

class _ReleasingChatRuntime extends LocalAiChatRuntime
    implements LocalAiModelFileHolder {
  int releaseCount = 0;

  @override
  Future<void> releaseModelFiles() async => releaseCount++;

  @override
  Future<String> sendMessage({
    required InstalledLocalModel model,
    required String message,
    String? systemPrompt,
    int maxTokens = 4096,
  }) async => '';

  @override
  Stream<String> sendMessageStream({
    required InstalledLocalModel model,
    required String message,
    String? systemPrompt,
    int maxTokens = 4096,
  }) => const Stream<String>.empty();
}
