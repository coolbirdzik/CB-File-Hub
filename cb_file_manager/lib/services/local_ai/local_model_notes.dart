/// Strengths and trade-offs shown next to each model in the installer, so
/// users can choose without reading model cards.
///
/// Kept apart from `HuggingFaceModelEntry`, whose JSON is cached on disk.
/// Like catalog descriptions this is English data. Numbers come from the
/// publishers' model cards and are marked as their claims.
class LocalModelNotes {
  final List<String> pros;
  final List<String> cons;

  /// A published result, credited to its publisher; null when there is none
  /// worth quoting. Never an estimate of ours.
  final String? benchmark;

  const LocalModelNotes({
    required this.pros,
    required this.cons,
    this.benchmark,
  });
}

const Map<String, LocalModelNotes> localModelNotes = {
  // Chat (CB Agent).
  'unsloth/Qwen3.5-4B-GGUF': LocalModelNotes(
    pros: [
      'Most reliable with file tools of the PC models',
      'Good Vietnamese and multilingual chat',
    ],
    cons: [
      'Thinks before answering, so replies take longer',
      'Needs ~4 GB RAM',
    ],
  ),
  'unsloth/Qwen3.5-2B-GGUF': LocalModelNotes(
    pros: ['Answers directly, quick on CPU', '1.3 GB download'],
    cons: ['Multi-step tool requests are less reliable than 4B'],
  ),
  'unsloth/Qwen3-4B-Instruct-2507-GGUF': LocalModelNotes(
    pros: ['No thinking phase: fast replies', 'Solid instruction following'],
    cons: ['Previous generation; Qwen3.5 4B handles tools better'],
  ),
  'unsloth/Qwen3-0.6B-GGUF': LocalModelNotes(
    pros: ['Smallest download (~400 MB)', 'Runs on almost any PC'],
    cons: ['Basic chat only; unreliable with file tools'],
  ),
  'ggml-org/Qwen3-1.7B-GGUF': LocalModelNotes(
    pros: ['Small, with optional thinking'],
    cons: ['Superseded by Qwen3.5 2B at the same size'],
  ),
  'unsloth/Qwen3.5-9B-GGUF': LocalModelNotes(
    pros: [
      'Largest Qwen3.5: stronger reasoning than the recommended 4B',
      'Better at long, multi-step tool requests',
    ],
    cons: [
      '5.7 GB download; needs ~8 GB free RAM',
      'Slow without a GPU; meant for desktops, not phones',
    ],
  ),
  'litert-community/gemma-4-E2B-it-litert-lm': LocalModelNotes(
    pros: ['Fast on the phone GPU', 'Follows file tools; speaks Vietnamese'],
    cons: ['Needs ~2 GB of free memory'],
  ),
  'litert-community/gemma-4-E4B-it-litert-lm': LocalModelNotes(
    pros: ['Stronger Gemma 4 for multi-step tasks'],
    cons: ['Slower; for phones with 8 GB of RAM or more'],
  ),
  'litert-community/Qwen3-1.7B': LocalModelNotes(
    pros: ['Under 1 GB; works on older phones'],
    cons: ['Multi-step tool requests are less reliable than Gemma 4'],
  ),
  'litert-community/Qwen3.5-0.8B': LocalModelNotes(
    pros: ['Smallest phone download'],
    cons: ['Not suited to file tool workflows'],
  ),

  // Speech recognition (subtitles).
  'ggml-org/cohere-transcribe-2.0-nano-GGUF': LocalModelNotes(
    pros: ['Lightest of the four GGUF recognizers'],
    cons: [
      'CPU only. Timing comes from voice detection, without word offsets.',
    ],
    benchmark:
        'Cohere · original model · FLEURS ↓ · 4.51% mean, JA CER 4.17%, VI WER 5.54%.',
  ),
  'ggml-org/cohere-transcribe-2.0-GGUF': LocalModelNotes(
    pros: ['Lowest mean error in the six-model FLEURS comparison'],
    cons: [
      'CPU only. Timing comes from voice detection, without word offsets.',
    ],
    benchmark:
        'Cohere · original model · FLEURS ↓ · 2.99% mean, JA CER 2.28%, VI WER 3.05%.',
  ),
  'ggml-org/Qwen3-ASR-0.6B-GGUF': LocalModelNotes(
    pros: ['Compact Qwen3-ASR, 30 languages'],
    cons: [
      'CPU only. Timing comes from voice detection, without word offsets.',
    ],
    benchmark:
        'Cohere · original model · FLEURS ↓ · 11.82% mean, JA CER 8.50%, VI WER 8.68%.',
  ),
  'ggml-org/Qwen3-ASR-1.7B-GGUF': LocalModelNotes(
    pros: ['Lower FLEURS error than Qwen3-ASR 0.6B'],
    cons: [
      'CPU only. Timing comes from voice detection, without word offsets.',
    ],
    benchmark:
        'Cohere · original model · FLEURS ↓ · 6.83% mean, JA CER 5.28%, VI WER 5.57%.',
  ),
  'whisper/tiny': LocalModelNotes(
    pros: ['Fastest; 78 MB', 'Works on weak CPUs'],
    cons: ['Frequent recognition mistakes'],
  ),
  'whisper/base': LocalModelNotes(
    pros: ['Light (148 MB) and quick'],
    cons: ['Noticeably less accurate than Small or Turbo'],
  ),
  'whisper/small': LocalModelNotes(
    pros: ['Balanced speed and accuracy on CPU'],
    cons: ['No Cantonese', 'Less accurate than Large v3 Turbo'],
  ),
  'whisper/large-v3-turbo-q5_0': LocalModelNotes(
    pros: [
      'Near Large v3 Turbo accuracy at a third of the size',
      '100 languages, including Cantonese',
    ],
    cons: ['Slower than Small on weak CPUs'],
  ),
  'whisper/large-v3-turbo': LocalModelNotes(
    pros: ['Full-precision Turbo: slightly more accurate than Q5'],
    cons: ['1.6 GB; needs fast hardware'],
  ),
  'whisper/large-v3-q5_0': LocalModelNotes(
    pros: ['Full Large v3 architecture in a smaller download'],
    cons: ['Slowest; needs fast hardware for real-time use'],
  ),
  'whisper/kotoba-v2.0-q5_0': LocalModelNotes(
    pros: ['Tuned for Japanese; faster than Large v3'],
    cons: ['Japanese audio only'],
    benchmark:
        'Kotoba (original model): 6.3x faster than Large v3; Japanese CER 11.6% vs 14.9% on ReazonSpeech, slightly behind Large v3 on CommonVoice and JSUT.',
  ),
  'whisper/phowhisper-small-q5_1': LocalModelNotes(
    pros: ['Lightweight Vietnamese recognition on CPU'],
    cons: ['Vietnamese only, less accurate than Medium on VIVOS'],
    benchmark:
        'VinAI · original PhoWhisper Small · Vietnamese WER ↓ · VIVOS 6.33%, CMV–Vi 11.08%.',
  ),
  'whisper/phowhisper-medium-q5_0': LocalModelNotes(
    pros: ['Vietnamese speech, compact 539 MB download'],
    cons: ['Vietnamese only, third-party quantization'],
    benchmark:
        'VinAI · original PhoWhisper Medium · Vietnamese WER ↓ · VIVOS 4.97%, CMV–Vi 8.27%.',
  ),
  'whisper/distil-large-v3.5-q5_0': LocalModelNotes(
    pros: ['Efficient decoding of short English clips'],
    cons: ['English only, weaker than Turbo on long-form audio'],
    benchmark:
        'Distil-Whisper · original model · English OOD WER ↓ · short form 7.08%, long form 11.39%.',
  ),
  'nvidia/nemotron-3.5-asr-streaming-0.6b': LocalModelNotes(
    pros: [
      'Word-level timestamps',
      'NVIDIA reports 11.2% WER for Vietnamese (FLEURS)',
    ],
    cons: ['Windows only', '32 languages, fewer than Whisper'],
  ),

  // Subtitle translation.
  'tencent/Hy-MT2-1.8B-GGUF': LocalModelNotes(
    pros: ['Fast on CPU; 1.1 GB', 'Previous default; long tested in this app'],
    cons: ['33 languages; Hy-MT3 covers more'],
  ),
  'tencent/Hy-MT2-1.8B-GGUF-Q8_0': LocalModelNotes(
    pros: ['Near-lossless quality of the 1.8B model'],
    cons: ['1.9 GB and a little slower than Q4'],
  ),
  'tencent/Hy-MT2-7B-GGUF': LocalModelNotes(
    pros: ['Best Hy-MT2 quality'],
    cons: ['4.6 GB; slow without a GPU'],
  ),
  'tencent/Hy-MT3-1.8B-GGUF': LocalModelNotes(
    pros: [
      'Newest Tencent model (Nov 2026); 102 languages',
      'Tencent reports it beats Microsoft Translator on general translation',
    ],
    cons: [
      'Slightly larger than Hy-MT2 1.8B',
      'Less field-tested in this app than Hy-MT2',
    ],
    benchmark:
        'Tencent · original model · general translation TransRubric ↑ 75.05.',
  ),
  'tencent/Hy-MT3-7B-GGUF': LocalModelNotes(
    pros: ['Higher quality than Hy-MT3 1.8B; 102 languages'],
    cons: ['5.1 GB; slow without a GPU'],
    benchmark:
        'Tencent · original model · general translation TransRubric ↑ 86.12.',
  ),
  'IndexTeam/Index-Translate-2B-GGUF-IQ4_XS': LocalModelNotes(
    pros: ['Compact subtitle translation, about 78 MB smaller than Q4_K_M'],
    cons: ['Stronger quantization can reduce accuracy'],
    benchmark:
        'IndexTeam · original model · MuST-Cinema subtitle COMET-22 ↑ 0.8930. No separate IQ4_XS score.',
  ),
  'IndexTeam/Index-Translate-2B-GGUF': LocalModelNotes(
    pros: ['150 languages', 'Built for dubbing and subtitle-style translation'],
    cons: ['New in this app; less tested than Hy-MT'],
    benchmark:
        'IndexTeam · original model · MuST-Cinema subtitle COMET-22 ↑ 0.8930.',
  ),
  'IndexTeam/Index-Translate-9B-GGUF': LocalModelNotes(
    pros: [
      'Subtitle Edit recommends it for translating English subtitles',
      '150 languages',
    ],
    cons: ['5.8 GB; slow without a GPU', 'New in this app'],
    benchmark:
        'IndexTeam · original model · MuST-Cinema subtitle COMET-22 ↑ 0.8979.',
  ),
};
