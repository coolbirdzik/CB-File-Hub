import 'dart:io';

import 'speech_runtime.dart';

import '../../models/local_ai/local_ai_advisor_model.dart';

/// Speed/accuracy position of a subtitle model within its purpose.
enum SubtitleModelTier { fast, balanced, accurate }

enum SpeechMetric { average, japanese, vietnamese }

/// One evaluation protocol, independent of the installed, often quantized
/// artifacts. Never use these reference names as download or preference IDs.
/// https://huggingface.co/CohereLabs/cohere-transcribe-2.0#evaluation
class SpeechBenchmark {
  final String name;
  final double average, japanese, vietnamese;
  final String? catalogId;
  final String? parentOf;

  const SpeechBenchmark(
    this.name,
    this.average,
    this.japanese,
    this.vietnamese, {
    this.catalogId,
    this.parentOf,
  });

  static const _fleurs = [
    SpeechBenchmark(
      'Cohere Transcribe 2 · 2B',
      2.99,
      2.28,
      3.05,
      catalogId: 'ggml-org/cohere-transcribe-2.0-GGUF',
    ),
    SpeechBenchmark(
      'Cohere Transcribe 2 Nano · 450M',
      4.51,
      4.17,
      5.54,
      catalogId: 'ggml-org/cohere-transcribe-2.0-nano-GGUF',
    ),
    SpeechBenchmark(
      'Whisper Large v3',
      5.31,
      4.61,
      8.17,
      parentOf: 'whisper/large-v3-q5_0',
    ),
    SpeechBenchmark('Nemotron 3.5 Transcribe · 30B', 5.75, 4.05, 6.03),
    SpeechBenchmark(
      'Qwen3-ASR · 1.7B',
      6.83,
      5.28,
      5.57,
      catalogId: 'ggml-org/Qwen3-ASR-1.7B-GGUF',
    ),
    SpeechBenchmark(
      'Qwen3-ASR · 0.6B',
      11.82,
      8.50,
      8.68,
      catalogId: 'ggml-org/Qwen3-ASR-0.6B-GGUF',
    ),
  ];

  double error(SpeechMetric metric) => switch (metric) {
    SpeechMetric.average => average,
    SpeechMetric.japanese => japanese,
    SpeechMetric.vietnamese => vietnamese,
  };

  static List<SpeechBenchmark> ranked(SpeechMetric metric) =>
      _fleurs.toList()
        ..sort((a, b) => a.error(metric).compareTo(b.error(metric)));

  // The Q5 artifact uses the published *parent* result for reference.
  // It is not an installable Q8 version of the reference row.
  static SpeechBenchmark? originalFor(String id) => _fleurs
      .where((row) => row.catalogId == id || row.parentOf == id)
      .firstOrNull;

  /// Separate evaluations of the original models. These numbers never
  /// enter the cross-model sort, even when two datasets share a metric.
  static String? otherError(String id) => switch (id) {
    // kotoba-tech/kotoba-whisper-v2.0, Japanese character error
    'whisper/tiny' => 'JSUT Basic 5000 · JA CER 36.5%',
    'whisper/base' => 'JSUT Basic 5000 · JA CER 24.9%',
    'whisper/small' => 'JSUT Basic 5000 · JA CER 14.2%',
    'whisper/kotoba-v2.0-q5_0' =>
      'JSUT Basic 5000 · JA CER 8.4% · ReazonSpeech 11.6%',
    // VinAIResearch/PhoWhisper
    'whisper/phowhisper-small-q5_1' => 'VIVOS · VI WER 6.33%',
    'whisper/phowhisper-medium-q5_0' => 'VIVOS · VI WER 4.97%',
    // distil-whisper/distil-large-v3.5, short-form out-of-domain audio
    'whisper/large-v3-turbo' ||
    'whisper/large-v3-turbo-q5_0' => 'Distil-Whisper · EN OOD WER 7.30%',
    'whisper/distil-large-v3.5-q5_0' => 'Distil-Whisper · EN OOD WER 7.08%',
    SubtitleModelCatalog.nemotronId =>
      'NVIDIA FLEURS · JA CER 11.48% · VI WER 11.18%',
    _ => null,
  };
}

/// Subtitle-specific facts that the shared [HuggingFaceModelEntry] lacks.
class SubtitleModelProfile {
  final SubtitleModelTier tier;
  final bool recommended;

  /// Whisper v3 models have a Cantonese (`yue`) token; v1/v2-era ones do not.
  final bool cantonese;

  /// Set for speech models fine-tuned on a single audio language. Auto
  /// detection is then hidden and the source resolves to this code.
  final String? onlyLanguage;

  /// Speed on a typical PC CPU, 1 (slowest) to 5, relative to the other
  /// models of the same purpose. Not comparable across purposes.
  final int speed;

  /// Output quality, 1 to 5, relative to the other models of the purpose.
  final int quality;

  /// Approximate memory while running: the weights plus working buffers
  /// (whisper.cpp's published table for Whisper, weights + context for GGUF
  /// translators). An estimate, not a measurement on the user's PC.
  final double ramGb;

  const SubtitleModelProfile(
    this.tier, {
    required this.speed,
    required this.quality,
    required this.ramGb,
    this.recommended = false,
    this.cantonese = false,
    this.onlyLanguage,
  });
}

/// Desktop artifacts verified against the publishers' HF LFS metadata.
/// IDs identify an artifact, since several weights share a repository. Never
/// rename an existing ID: installed models and preferences refer to it.
///
/// Whisper speech models run on bundled whisper.cpp; Nemotron uses the
/// separate Windows NeMo-Speech.cpp worker. Translation
/// models run on the bundled llama-server (GGUF). Translation IDs must keep a
/// last path segment starting with `hy-mt` or `index-translate` so
/// `LlamaCppChatClient` applies deterministic, non-thinking sampling.
abstract final class SubtitleModelCatalog {
  static const _whisperRepo = 'ggerganov/whisper.cpp';
  static const nemotronId = 'nvidia/nemotron-3.5-asr-streaming-0.6b';
  static const nemotronArtifact = 'nemotron-3.5-asr-streaming-0.6b.q8_0.gguf';

  // sizeBytes includes both artifacts. The entry hash pins the decoder.
  static const projectors = <String, ({String name, int size, String sha256})>{
    'ggml-org/cohere-transcribe-2.0-nano-GGUF': (
      name: 'mmproj-cohere-transcribe-2.0-nano-Q8_0.gguf',
      size: 383457888,
      sha256:
          '8d63b09ac86cea21f190e35a3e7dabd0a1357499590fa9c7984c6e72c51ef90c',
    ),
    'ggml-org/cohere-transcribe-2.0-GGUF': (
      name: 'mmproj-cohere-transcribe-2.0-Q8_0.gguf',
      size: 2105130240,
      sha256:
          '0e454afa0be67a1bd0b9bd9ee04ddd3edaec613a0ba709d0ef9b067000b94a7a',
    ),
    'ggml-org/Qwen3-ASR-0.6B-GGUF': (
      name: 'mmproj-Qwen3-ASR-0.6B-Q8_0.gguf',
      size: 214392544,
      sha256:
          '3b5e371a03e7d14bc1b5a66f38ff3c5eec3a99b3f96deb72b3814da9adafb16d',
    ),
    'ggml-org/Qwen3-ASR-1.7B-GGUF': (
      name: 'mmproj-Qwen3-ASR-1.7B-Q8_0.gguf',
      size: 355709376,
      sha256:
          '24eaf9a96fa94fe36ed0c1de68d44cccdb3f2229ee614e5b1b5bab951bc37883',
    ),
  };
  static bool usesVad(String id) =>
      id.startsWith('whisper/') || projectors.containsKey(id);
  static String? ggufSpeechId(String path) {
    final name = File(path).uri.pathSegments.last;
    return entries
        .where(
          (e) => projectors.containsKey(e.id) && e.artifactFileName == name,
        )
        .firstOrNull
        ?.id;
  }

  static const entries = <HuggingFaceModelEntry>[
    HuggingFaceModelEntry(
      id: 'ggml-org/cohere-transcribe-2.0-nano-GGUF',
      displayName: 'Cohere Transcribe 2 Nano · 450M · Q8_0',
      purpose: LocalModelPurpose.speech,
      description:
          '14 languages · Vulkan on Windows x64 or CPU · speech regions timed by VAD. Includes audio encoder.',
      revision: 'b136349f147af4160b079e667e00601eda37a4a8',
      artifactFileName: 'cohere-transcribe-2.0-nano-Q8_0.gguf',
      sizeBytes: 473022432,
      license: 'Apache 2.0',
      sha256:
          'f74c2d3aad7fd4d21a35d4f073c52f773174f23f08e45714310defbc5ca711b7',
    ),
    HuggingFaceModelEntry(
      id: 'ggml-org/cohere-transcribe-2.0-GGUF',
      displayName: 'Cohere Transcribe 2 · 2B · Q8_0',
      purpose: LocalModelPurpose.speech,
      description:
          '14 languages · Vulkan on Windows x64 or CPU · speech regions timed by VAD. Includes audio encoder.',
      revision: 'b26fe47af11efd31155c56ae45299a56840fcfb8',
      artifactFileName: 'cohere-transcribe-2.0-Q8_0.gguf',
      sizeBytes: 2266061120,
      license: 'Apache 2.0',
      sha256:
          '5f116bff673ecc27741874ee67d1a21e81afac19ea6bdf0444a49d91dbf1077b',
    ),
    HuggingFaceModelEntry(
      id: 'ggml-org/Qwen3-ASR-0.6B-GGUF',
      displayName: 'Qwen3-ASR · 0.6B · Q8_0',
      purpose: LocalModelPurpose.speech,
      description:
          '30 languages · Vulkan on Windows x64 or CPU · speech regions timed by VAD. Includes audio encoder.',
      revision: 'b98bf4381df3b400b929dcaff0dc83b6dafe221b',
      artifactFileName: 'Qwen3-ASR-0.6B-Q8_0.gguf',
      sizeBytes: 1019142080,
      license: 'Apache 2.0',
      sha256:
          '05c9e10cecb37f6fc0cac0e786195dba82f12c15021f0b8a09473dbf3b6f090d',
    ),
    HuggingFaceModelEntry(
      id: 'ggml-org/Qwen3-ASR-1.7B-GGUF',
      displayName: 'Qwen3-ASR · 1.7B · Q8_0',
      purpose: LocalModelPurpose.speech,
      description:
          '30 languages · Vulkan on Windows x64 or CPU · speech regions timed by VAD. Includes audio encoder.',
      revision: '3b2c29585c2180452ccb14d3b6b58127f352400d',
      artifactFileName: 'Qwen3-ASR-1.7B-Q8_0.gguf',
      sizeBytes: 2520744608,
      license: 'Apache 2.0',
      sha256:
          'cd5f5ce9d7c9c03ff47d54d7f2726e63a39e61e3001640c5d08b6e4d3aed1e6d',
    ),
    // Multilingual Whisper, then language-specific models and Nemotron.
    HuggingFaceModelEntry(
      id: 'whisper/tiny',
      repositoryId: _whisperRepo,
      displayName: 'Whisper Tiny',
      purpose: LocalModelPurpose.speech,
      description: '99 languages · fastest, for weak CPUs; frequent mistakes.',
      artifactFileName: 'ggml-tiny.bin',
      sizeBytes: 77691713,
      license: 'MIT',
      sha256:
          'be07e048e1e599ad46341c8d2a135645097a538221678b7acdd1b1919c6e1b21',
    ),
    HuggingFaceModelEntry(
      id: 'whisper/base',
      repositoryId: _whisperRepo,
      displayName: 'Whisper Base',
      purpose: LocalModelPurpose.speech,
      description: '99 languages · lightweight; lower accuracy.',
      artifactFileName: 'ggml-base.bin',
      sizeBytes: 147951465,
      license: 'MIT',
      sha256:
          '60ed5bc3dd14eea856493d334349b405782ddcaf0028d4b5df4088345fba2efe',
    ),
    HuggingFaceModelEntry(
      id: 'whisper/small',
      repositoryId: _whisperRepo,
      displayName: 'Whisper Small',
      purpose: LocalModelPurpose.speech,
      description: '99 languages · balanced speed and accuracy on CPU.',
      artifactFileName: 'ggml-small.bin',
      sizeBytes: 487601967,
      license: 'MIT',
      sha256:
          '1be3a9b2063867b937e64e2ec7483364a79917e157fa98c5d94b5c1fffea987b',
    ),
    HuggingFaceModelEntry(
      id: 'whisper/large-v3-turbo-q5_0',
      repositoryId: _whisperRepo,
      displayName: 'Whisper Large v3 Turbo · Q5_0',
      purpose: LocalModelPurpose.speech,
      description:
          '100 languages · near Turbo accuracy at a third of the download.',
      artifactFileName: 'ggml-large-v3-turbo-q5_0.bin',
      sizeBytes: 574041195,
      license: 'MIT',
      sha256:
          '394221709cd5ad1f40c46e6031ca61bce88931e6e088c188294c6d5a55ffa7e2',
    ),
    HuggingFaceModelEntry(
      id: 'whisper/large-v3-turbo',
      repositoryId: _whisperRepo,
      displayName: 'Whisper Large v3 Turbo',
      purpose: LocalModelPurpose.speech,
      description:
          '100 languages · full-precision Turbo; faster hardware recommended.',
      artifactFileName: 'ggml-large-v3-turbo.bin',
      sizeBytes: 1624555275,
      license: 'MIT',
      sha256:
          '1fc70f774d38eb169993ac391eea357ef47c88757ef72ee5943879b7e8e2bc69',
    ),
    HuggingFaceModelEntry(
      id: 'whisper/large-v3-q5_0',
      repositoryId: _whisperRepo,
      displayName: 'Whisper Large v3 · Q5_0',
      purpose: LocalModelPurpose.speech,
      description: '100 languages · full Large v3 architecture, slow on CPU.',
      artifactFileName: 'ggml-large-v3-q5_0.bin',
      sizeBytes: 1081140203,
      license: 'MIT',
      sha256:
          'd75795ecff3f83b5faa89d1900604ad8c780abd5739fae406de19f23ecd98ad1',
    ),
    HuggingFaceModelEntry(
      id: 'whisper/kotoba-v2.0-q5_0',
      repositoryId: 'kotoba-tech/kotoba-whisper-v2.0-ggml',
      displayName: 'Kotoba Whisper v2.0 · Q5_0',
      purpose: LocalModelPurpose.speech,
      description:
          'Japanese audio only · distilled from Large v3 for Japanese; fast.',
      artifactFileName: 'ggml-kotoba-whisper-v2.0-q5_0.bin',
      sizeBytes: 537819875,
      license: 'Apache 2.0',
      sha256:
          '4a3b92192b5d3578ff854a5876213e2e27af0c2d357492c2d14271e82c303658',
    ),
    HuggingFaceModelEntry(
      id: 'whisper/phowhisper-small-q5_1',
      repositoryId: 'ben7697/phowhisper-ggml',
      displayName: 'PhoWhisper Small · Q5_1',
      purpose: LocalModelPurpose.speech,
      description:
          'Vietnamese only · VinAI model, community GGML conversion by ben7697.',
      revision: 'f8428dcf139efb71ca8c38015ec3451f11953892',
      artifactFileName: 'ggml-phowhisper-small-q5_1.bin',
      sizeBytes: 190085504,
      license: 'BSD-3-Clause',
      sha256:
          'c93fb04f6f586de4eb9b82501f371d4b0bdd033e266264a5ab4f787dea25343e',
    ),
    HuggingFaceModelEntry(
      id: 'whisper/phowhisper-medium-q5_0',
      repositoryId: 'ben7697/phowhisper-ggml',
      displayName: 'PhoWhisper Medium · Q5_0',
      purpose: LocalModelPurpose.speech,
      description:
          'Vietnamese only · VinAI model, community GGML conversion by ben7697.',
      revision: 'f8428dcf139efb71ca8c38015ec3451f11953892',
      artifactFileName: 'ggml-phowhisper-medium-q5_0.bin',
      sizeBytes: 539212484,
      license: 'BSD-3-Clause',
      sha256:
          'e2cd4ceda28646fc74e48f171fad8ebd75e0ab06817d70349bc42ae2335bfc27',
    ),
    HuggingFaceModelEntry(
      id: 'whisper/distil-large-v3.5-q5_0',
      repositoryId: 'Pomni/distil-large-v3.5-ggml-allquants',
      displayName: 'Distil-Whisper Large v3.5 · Q5_0',
      purpose: LocalModelPurpose.speech,
      description:
          'English only · distilled for short clips, community GGML conversion by Pomni.',
      revision: '714de4d2bab7d93d962fd7a0febd86fb534d0c07',
      artifactFileName: 'ggml-distil-large-v3.5-q5_0.bin',
      sizeBytes: 537819875,
      license: 'MIT',
      sha256:
          'e1cd9d36ee8628206fe0c8f9e067ee2679409b5845b4c4a14a7e2dd906fb9a19',
    ),
    HuggingFaceModelEntry(
      id: nemotronId,
      displayName: 'Nemotron 3.5 ASR 0.6B · Q8_0',
      purpose: LocalModelPurpose.speech,
      description:
          'NVIDIA · 32 transcription-ready/broad-coverage locales · Vulkan with CPU fallback (Windows) · word timestamps. '
          'Publisher FLEURS error rates (original checkpoint, 1.12 s context, explicit language; lower is better): '
          'JA CER 11.48%, VI WER 11.18%, EN WER 7.91%. Auto: 11.66%, 11.22%, 8.84%. '
          'NVIDIA reports 240–2,400 concurrent real-time streams on one H100 (80–1,120 ms chunks). '
          'Source: NVIDIA Nemotron 3.5 ASR model card. Not measurements of this Q8 build or your PC.',
      revision: 'ea30d66debe3740a08b573244286791d423d6b3e',
      artifactFileName: nemotronArtifact,
      sizeBytes: 742090464,
      license: 'OpenMDW-1.1',
      sha256:
          '3fc991d3badad7277c11030a7519832cddaf2057aafed6d4b25147e953a070b1',
    ),

    // Subtitle translation (Hy-MT2: 33 languages, Apache 2.0).
    HuggingFaceModelEntry(
      id: 'tencent/Hy-MT2-1.8B-GGUF',
      displayName: 'Hy-MT2 1.8B · Q4_K_M',
      purpose: LocalModelPurpose.translation,
      description: '33 languages · translation model; fast on CPU.',
      artifactFileName: 'Hy-MT2-1.8B-Q4_K_M.gguf',
      sizeBytes: 1133080448,
      license: 'Apache 2.0',
      sha256:
          'dc5f44fcf1fa496ee7ad725982c0c8c553a4de00259b53af84c4b89fb0c06699',
    ),
    HuggingFaceModelEntry(
      id: 'tencent/Hy-MT2-1.8B-GGUF-Q8_0',
      repositoryId: 'tencent/Hy-MT2-1.8B-GGUF',
      displayName: 'Hy-MT2 1.8B · Q8_0',
      purpose: LocalModelPurpose.translation,
      description: '33 languages · near-lossless 1.8B; slightly slower.',
      artifactFileName: 'Hy-MT2-1.8B-Q8_0.gguf',
      sizeBytes: 1908528192,
      license: 'Apache 2.0',
      sha256:
          '5c3fe0b1408a5ceb0143184ef247b11b579c525f4b02b060e6c851bb76fef1a4',
    ),
    HuggingFaceModelEntry(
      id: 'tencent/Hy-MT2-7B-GGUF',
      displayName: 'Hy-MT2 7B · Q4_K_M',
      purpose: LocalModelPurpose.translation,
      description:
          '33 languages · largest Hy-MT2 option here, faster hardware recommended.',
      artifactFileName: 'Hy-MT2-7B-Q4_K_M.gguf',
      sizeBytes: 4624648896,
      license: 'Apache 2.0',
      sha256:
          '9f96256500f3fc1ab4d64336b58f52a949a95ad7516b0c229476eef782f9f77b',
    ),
    // Hy-MT3 (2026-11): same HunYuan dense architecture and prompt as Hy-MT2,
    // 102 languages. Verified against HF LFS metadata on 2026-12-12.
    HuggingFaceModelEntry(
      id: 'tencent/Hy-MT3-1.8B-GGUF',
      displayName: 'Hy-MT3 1.8B · Q4_K_M',
      purpose: LocalModelPurpose.translation,
      description:
          '102 languages · newest Tencent translation model; fast on CPU.',
      revision: '02969629feae5b30a9c084179517a5de188f8862',
      artifactFileName: 'Hy-MT3-1.8B-Q4_K_M.gguf',
      sizeBytes: 1348432160,
      license: 'Apache 2.0',
      sha256:
          'bae6e591103654ff43ef0de7d1492f6e6df1f955505f6bb2cc52e86fc399a942',
    ),
    HuggingFaceModelEntry(
      id: 'tencent/Hy-MT3-7B-GGUF',
      displayName: 'Hy-MT3 7B · Q4_K_M',
      purpose: LocalModelPurpose.translation,
      description:
          '102 languages · higher-quality Hy-MT3; faster hardware recommended.',
      revision: '4447cb3fa166b0a9b7219fe942a7fa979ac46423',
      artifactFileName: 'Hy-MT3-7B-Q4_K_M.gguf',
      sizeBytes: 5145531232,
      license: 'Apache 2.0',
      sha256:
          'e08a5098918c6615e1a84fbe714637237bfdc832e17761bdde4bb65878eb17c9',
    ),
    // Index-Translate (Bilibili, 2026-10): Qwen3.5-based, run with thinking
    // off and greedy decoding as its model card requires.
    HuggingFaceModelEntry(
      id: 'IndexTeam/Index-Translate-2B-GGUF-IQ4_XS',
      repositoryId: 'IndexTeam/Index-Translate-2B-GGUF',
      displayName: 'Index-Translate 2B · IQ4_XS',
      purpose: LocalModelPurpose.translation,
      description:
          '150 languages · compact subtitle translation, smaller than Q4_K_M.',
      revision: '3a0eca6ce931d88d00614d427ab3ed8ff0743902',
      artifactFileName: 'Index-Translate-2B.IQ4_XS.gguf',
      sizeBytes: 1234377216,
      license: 'Apache 2.0',
      sha256:
          '9040932150572dc8e06eb2a172c50cf59839d6ad794233bca2dec0e95f701d07',
    ),
    HuggingFaceModelEntry(
      id: 'IndexTeam/Index-Translate-2B-GGUF',
      displayName: 'Index-Translate 2B · Q4_K_M',
      purpose: LocalModelPurpose.translation,
      description:
          '150 languages · small model tuned for dubbing and subtitles.',
      revision: '3a0eca6ce931d88d00614d427ab3ed8ff0743902',
      artifactFileName: 'Index-Translate-2B.Q4_K_M.gguf',
      sizeBytes: 1312164352,
      license: 'Apache 2.0',
      sha256:
          '044b313d29342bd3b2c77cbb64023ca0d209bd9b3247763f9d162767ef2d746a',
    ),
    HuggingFaceModelEntry(
      id: 'IndexTeam/Index-Translate-9B-GGUF',
      displayName: 'Index-Translate 9B · Q4_K_M',
      purpose: LocalModelPurpose.translation,
      description:
          '150 languages · high-quality subtitle translation for fast PCs.',
      revision: '645939fbab839a656f1bc39975a872bc8ad749f8',
      artifactFileName: 'Index-Translate-9B.Q4_K_M.gguf',
      sizeBytes: 5780090304,
      license: 'Apache 2.0',
      sha256:
          '9cc6758b0007f4cbf42ea3400768cbff91ae74ef8d640e467158348426d33713',
    ),
  ];

  // Speech speed is CPU speed: the encoder dominates there, so Turbo, which
  // keeps Large v3's encoder, is slower than Small despite its GPU speedup.
  // Quality follows the publishers' own comparisons where they exist (Hy-MT3
  // 1.8B over Hy-MT2-30B; Index 2B and 9B within 0.005 on MuST-Cinema) and
  // stays neutral where they do not (Nemotron vs Whisper).
  static const profiles = <String, SubtitleModelProfile>{
    'ggml-org/cohere-transcribe-2.0-nano-GGUF': SubtitleModelProfile(
      SubtitleModelTier.accurate,
      speed: 3,
      quality: 5,
      ramGb: 1.3,
    ),
    'ggml-org/cohere-transcribe-2.0-GGUF': SubtitleModelProfile(
      SubtitleModelTier.accurate,
      speed: 2,
      quality: 5,
      ramGb: 3.6,
    ),
    'ggml-org/Qwen3-ASR-0.6B-GGUF': SubtitleModelProfile(
      SubtitleModelTier.balanced,
      speed: 3,
      quality: 3,
      ramGb: 1.8,
    ),
    'ggml-org/Qwen3-ASR-1.7B-GGUF': SubtitleModelProfile(
      SubtitleModelTier.balanced,
      speed: 2,
      quality: 4,
      ramGb: 3.8,
    ),
    'whisper/tiny': SubtitleModelProfile(
      SubtitleModelTier.fast,
      speed: 5,
      quality: 1,
      ramGb: 0.3,
    ),
    'whisper/base': SubtitleModelProfile(
      SubtitleModelTier.fast,
      speed: 4,
      quality: 2,
      ramGb: 0.4,
    ),
    'whisper/small': SubtitleModelProfile(
      SubtitleModelTier.balanced,
      speed: 3,
      quality: 3,
      ramGb: 0.9,
    ),
    'whisper/large-v3-turbo-q5_0': SubtitleModelProfile(
      SubtitleModelTier.balanced,
      speed: 2,
      quality: 4,
      ramGb: 1.0,
      recommended: true,
      cantonese: true,
    ),
    'whisper/large-v3-turbo': SubtitleModelProfile(
      SubtitleModelTier.accurate,
      speed: 2,
      quality: 4,
      ramGb: 2.0,
      cantonese: true,
    ),
    'whisper/large-v3-q5_0': SubtitleModelProfile(
      SubtitleModelTier.accurate,
      speed: 1,
      quality: 5,
      ramGb: 2.0,
      cantonese: true,
    ),
    'whisper/kotoba-v2.0-q5_0': SubtitleModelProfile(
      SubtitleModelTier.balanced,
      speed: 2,
      quality: 4,
      ramGb: 1.0,
      onlyLanguage: 'ja',
    ),
    'whisper/phowhisper-small-q5_1': SubtitleModelProfile(
      SubtitleModelTier.balanced,
      speed: 3,
      quality: 3,
      ramGb: 0.6,
      onlyLanguage: 'vi',
    ),
    'whisper/phowhisper-medium-q5_0': SubtitleModelProfile(
      SubtitleModelTier.balanced,
      speed: 2,
      quality: 4,
      ramGb: 1.2,
      onlyLanguage: 'vi',
    ),
    'whisper/distil-large-v3.5-q5_0': SubtitleModelProfile(
      SubtitleModelTier.balanced,
      speed: 2,
      quality: 4,
      ramGb: 1,
      onlyLanguage: 'en',
    ),
    nemotronId: SubtitleModelProfile(
      SubtitleModelTier.balanced,
      speed: 3,
      quality: 3,
      ramGb: 1.0,
    ),
    'tencent/Hy-MT2-1.8B-GGUF': SubtitleModelProfile(
      SubtitleModelTier.fast,
      speed: 5,
      quality: 2,
      ramGb: 1.5,
    ),
    'tencent/Hy-MT2-1.8B-GGUF-Q8_0': SubtitleModelProfile(
      SubtitleModelTier.balanced,
      speed: 4,
      quality: 2,
      ramGb: 2.3,
    ),
    'tencent/Hy-MT2-7B-GGUF': SubtitleModelProfile(
      SubtitleModelTier.accurate,
      speed: 2,
      quality: 4,
      ramGb: 5.5,
    ),
    'tencent/Hy-MT3-1.8B-GGUF': SubtitleModelProfile(
      SubtitleModelTier.fast,
      speed: 5,
      quality: 4,
      ramGb: 1.7,
      recommended: true,
    ),
    'tencent/Hy-MT3-7B-GGUF': SubtitleModelProfile(
      SubtitleModelTier.accurate,
      speed: 2,
      quality: 5,
      ramGb: 6.0,
    ),
    'IndexTeam/Index-Translate-2B-GGUF-IQ4_XS': SubtitleModelProfile(
      SubtitleModelTier.fast,
      speed: 4,
      quality: 3,
      ramGb: 1.6,
    ),
    'IndexTeam/Index-Translate-2B-GGUF': SubtitleModelProfile(
      SubtitleModelTier.fast,
      speed: 4,
      quality: 4,
      ramGb: 1.7,
    ),
    'IndexTeam/Index-Translate-9B-GGUF': SubtitleModelProfile(
      SubtitleModelTier.accurate,
      speed: 1,
      quality: 4,
      ramGb: 7.0,
    ),
  };

  // A total order shared by the picker, installer and ranking dialog.
  static int compare(HuggingFaceModelEntry a, HuggingFaceModelEntry b) {
    final left = profiles[a.id], right = profiles[b.id];
    if (left == null || right == null) {
      return left == null ? (right == null ? 0 : 1) : -1;
    }
    final byQuality = right.quality.compareTo(left.quality);
    if (byQuality != 0) return byQuality;
    final aError =
        SpeechBenchmark.originalFor(a.id)?.average ?? double.infinity;
    final bError =
        SpeechBenchmark.originalFor(b.id)?.average ?? double.infinity;
    final byError = aError.compareTo(bError);
    if (byError != 0) return byError;
    final bySpeed = right.speed.compareTo(left.speed);
    if (bySpeed != 0) return bySpeed;
    final bySize = (a.sizeBytes ?? 0).compareTo(b.sizeBytes ?? 0);
    return bySize != 0 ? bySize : a.id.compareTo(b.id);
  }

  static final _ranks = <String, int>{
    for (final purpose in [
      LocalModelPurpose.speech,
      LocalModelPurpose.translation,
    ])
      for (final (index, entry) in forPurpose(purpose).indexed)
        entry.id: index + 1,
  };

  static int? rank(String id) => _ranks[id];

  static List<HuggingFaceModelEntry> get availableEntries => entries
      .where(
        (entry) => !projectors.containsKey(entry.id) || SpeechRuntime.supported,
      )
      .where((entry) => entry.id != nemotronId || Platform.isWindows)
      .toList();

  static List<HuggingFaceModelEntry> forPurpose(LocalModelPurpose purpose) =>
      availableEntries.where((e) => e.purpose == purpose).toList()
        ..sort(compare);
}
