import 'dart:io';

import '../../models/local_ai/local_ai_advisor_model.dart';

/// Speed/accuracy position of a subtitle model within its purpose.
enum SubtitleModelTier { fast, balanced, accurate }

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

  static const entries = <HuggingFaceModelEntry>[
    // Speech recognition, ordered fastest → most accurate.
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
      description:
          '100 languages · most accurate Whisper, slowest; faster hardware recommended.',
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
      id: nemotronId,
      displayName: 'Nemotron 3.5 ASR 0.6B · Q8_0',
      purpose: LocalModelPurpose.speech,
      description:
          'NVIDIA · 32 transcription-ready/broad-coverage locales · local CPU (Windows) · word timestamps. '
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
          '33 languages · best translation quality, slowest; faster hardware recommended.',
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
          '150 languages · strongest subtitle translator here; needs a fast PC.',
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
  // 1.8B over Hy-MT2-30B; Index 2B and 9B within 0.005 on subtitles) and
  // stays neutral where they do not (Nemotron vs Whisper).
  static const profiles = <String, SubtitleModelProfile>{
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

  static List<HuggingFaceModelEntry> get availableEntries => entries
      .where((entry) => entry.id != nemotronId || Platform.isWindows)
      .toList();

  static List<HuggingFaceModelEntry> forPurpose(LocalModelPurpose purpose) =>
      availableEntries.where((e) => e.purpose == purpose).toList();
}
